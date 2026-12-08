#!/usr/bin/env python3
"""Run original annotation book producers, projection and filters on Apple Foundation."""
import argparse
import datetime
import hashlib
import json
from pathlib import Path
import platform
import subprocess
import sys
import time

TEST_ROOT = "Tests/AnnotationBookIdentity"
FULL_SOURCES = [
    "Source/Features/Annotations/Models/AnnotationNode.swift",
    "Source/Features/Annotations/Models/Annotation.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/Features/Library/Models/BooksData.swift",
    "Source/Features/Annotations/ViewModel/AnnotationTreeFilter.swift",
    "Source/Features/Annotations/Models/AnnotationSortOption.swift",
    "Source/Features/Annotations/Models/AnnotationChangeTypes.swift",
    "Source/Extensions/RandomAccessCollection+Insertion.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    "Source/Core/TextProcessing/StringInterner.swift",
]
TREE = "Source/Features/Annotations/Database/AnnotationTreeBuilder.swift"
VIEW_MODEL = "Source/Features/Annotations/ViewModel/AnnotationViewModel.swift"
TEXT_CLEANING = "Source/Core/TextProcessing/String+TextCleaning.swift"
CATALOG = "Source/Features/Annotations/Models/Annotation.xcstrings"
MEMBERS = [
    "    private func populateBookTree(root:",
    "    private func handleAddBookGrouping(",
    "    private func findOrCreateBookNode(",
    "    private func sortNodeChildren(_ node:",
    "    private func sortNodeChildrenInternal(",
    "    private func compareNodes(_ lhs: AnnotationNode, _ rhs: AnnotationNode) -> Bool",
    "    private func compareNodes(_ lhs: AnnotationNode, _ rhs: AnnotationNode, cache:",
    "    private func compareAnnotationProperties(",
    "    private func maxCreatedAt(",
    "    private func compareGroupNodes(",
    "    private func displayTitle(",
]
TREE_SHELL_HEAD = """import Foundation
import Combine

// Test-only class shell; original initializer, Store, queue and subscriptions are not executed.
final class AnnotationTreeBuilder {
    private var sortOption: AnnotationSortOption
    let diffPublisher = PassthroughSubject<AnnotationTreeDiff?, Never>()
    init(field: AnnotationSortField = .context, ascending: Bool = true) {
        sortOption = AnnotationSortOption(field: field, isAscending: ascending)
    }
    func fixturePopulate(root: AnnotationNode, annotations: [Annotation], titles: [Int: String]) {
        populateBookTree(root: root, annotations: annotations, bookTitles: titles)
    }
    func fixtureAdd(_ annotation: Annotation, root: AnnotationNode) {
        handleAddBookGrouping(annotation, root: root, annotationId: annotation.id!)
    }
    func fixtureGroup(_ id: Int, root: AnnotationNode) -> AnnotationNode {
        findOrCreateBookNode(for: id, in: root)
    }
    func fixtureSort(_ root: AnnotationNode) {
        sortNodeChildren(root)
    }
"""

def sha(data):
    return hashlib.sha256(data).hexdigest()

def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()

def original_member(text, marker):
    if text.count(marker) != 1:
        raise ValueError("Expected exactly one original member: " + marker)
    start = text.index(marker)
    end = text.index("\n    }\n", start) + len("\n    }\n")
    return text[start:end]

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-root", required=True, type=Path)
    parser.add_argument("--output-root", required=True, type=Path)
    parser.add_argument("--phase", required=True)
    parser.add_argument("--source-sha", required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        parser.error("Actual Apple Foundation, Combine and string symbol tools are required.")
    root = args.source_root.resolve()
    out = args.output_root.resolve()
    out.mkdir(parents=True, exist_ok=False)
    inputs = out / "inputs"
    generated = out / "generated"
    generated.mkdir()
    manifest = {
        "phase": args.phase, "base": args.source_sha,
        "at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "qualification": {
            "fullOriginalProductionFiles": FULL_SOURCES,
            "originalResource": CATALOG,
            "exactExtractedOriginalMembers": MEMBERS,
            "valueDeclarations": ["AnnotationSearchScope", "SwiftUIAnnotationNode"],
            "normalizerDependencyMember": "String.removingHarakat",
            "classShell": "Test-only AnnotationTreeBuilder initializer/sort option and public wrappers",
            "boundary": "Read-only in-memory LibraryDataManager.getBook returning full original BooksData values",
            "actualPublicationType": "Combine.PassthroughSubject<AnnotationTreeDiff?, Never>",
            "notClaimed": ["store/database", "tree queue/event subscription", "backend metadata acceptance",
                           "mounted UIKit/SwiftUI", "application", "SDK", "annotation import"],
        },
        "inputs": [], "commands": [], "extracted": [],
    }
    relatives = FULL_SOURCES + [
        TREE, VIEW_MODEL, TEXT_CLEANING, CATALOG,
        TEST_ROOT + "/Cases.swift", TEST_ROOT + "/MetadataBoundary.swift", TEST_ROOT + "/run.py",
    ]
    for relative in relatives:
        data = (root / relative).read_bytes()
        target = inputs / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        manifest["inputs"].append({
            "path": relative, "bytes": len(data), "sha256": sha(data), "gitBlob": blob(data)
        })

    def extract_record(path, name, source):
        data = source.encode()
        manifest["extracted"].append({
            "path": path, "member": name, "sha256": sha(data), "bytes": len(data),
        })
        return source

    tree_source = (inputs / TREE).read_text()
    members = [
        extract_record(TREE, marker.strip(), original_member(tree_source, marker))
        for marker in MEMBERS
    ]
    (generated / "OriginalTreeBuilderMembers.swift").write_text(
        TREE_SHELL_HEAD + "\n" + "\n".join(members) + "}\n"
    )
    vm = (inputs / VIEW_MODEL).read_text()
    start = vm.index("enum AnnotationSearchScope:")
    end = vm.index("\n@Observable", start)
    values = extract_record(VIEW_MODEL, "AnnotationSearchScope and SwiftUIAnnotationNode", vm[start:end])
    (generated / "OriginalAnnotationValueDeclarations.swift").write_text("import Foundation\n\n" + values)
    clean = (inputs / TEXT_CLEANING).read_text()
    harakat = extract_record(
        TEXT_CLEANING, "String.removingHarakat",
        original_member(clean, "    func removingHarakat() -> String"),
    )
    (generated / "OriginalRemovingHarakat.swift").write_text("import Foundation\n\nextension String {\n" + harakat + "}\n")

    def run(name, command):
        started = time.time()
        result = subprocess.run(command, capture_output=True, text=True, timeout=90)
        (out / (name + ".stdout.txt")).write_text(result.stdout)
        (out / (name + ".stderr.txt")).write_text(result.stderr)
        manifest["commands"].append({
            "name": name, "command": command, "exit": result.returncode,
            "started": started, "seconds": round(time.time() - started, 4),
        })
        return result

    sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    swiftc = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
    manifest["toolchain"] = {
        "swiftc": swiftc, "sdk": sdk, "host": platform.platform(),
        "swift": subprocess.check_output([swiftc, "--version"], text=True, stderr=subprocess.STDOUT).strip(),
        "xcode": subprocess.check_output(["xcodebuild", "-version"], text=True).strip(),
        "target": "arm64-apple-macos15.0", "jobs": 1,
    }
    symbols_dir = generated / "symbols"
    symbols_dir.mkdir()
    symbols = run("symbols", [
        "xcrun", "xcstringstool", "generate-symbols", str(inputs / CATALOG),
        "--output-directory", str(symbols_dir), "--language", "swift",
    ])
    symbol_files = sorted(symbols_dir.glob("*.swift"))
    generated_files = sorted(generated.glob("*.swift")) + symbol_files
    manifest["generatedFiles"] = [
        {"path": str(p.relative_to(generated)), "sha256": sha(p.read_bytes()), "bytes": p.stat().st_size}
        for p in generated_files
    ]
    compile_exit = None
    runtime_exit = None
    cases = None
    final_exit = symbols.returncode or (0 if symbol_files else 1)
    if not final_exit:
        executable = out / "AnnotationBookIdentityCases"
        compilation = run("compile", [
            swiftc, "-parse-as-library", "-swift-version", "6",
            "-strict-concurrency=complete", "-module-name", "Maktabah",
            "-target", manifest["toolchain"]["target"], "-sdk", sdk, "-j", "1",
            "-module-cache-path", str(out / "module-cache"),
            *[str(inputs / p) for p in FULL_SOURCES],
            *[str(p) for p in generated_files],
            str(inputs / TEST_ROOT / "MetadataBoundary.swift"),
            str(inputs / TEST_ROOT / "Cases.swift"), "-o", str(executable),
        ])
        compile_exit = compilation.returncode
        final_exit = compile_exit
        if not compile_exit:
            execution = run("cases", [str(executable)])
            runtime_exit = execution.returncode
            final_exit = runtime_exit
            (out / "CASES.json").write_text(execution.stdout)
            try:
                cases = json.loads(execution.stdout)
                checks = cases.get("checks")
                if not isinstance(checks, list) or not checks:
                    raise ValueError("Missing actual check rows")
                actual_passed = sum(c.get("passed") is True for c in checks)
                actual_failed = len(checks) - actual_passed
                if actual_failed or cases["failed"] != actual_failed or cases["passed"] != actual_passed:
                    final_exit = final_exit or 1
                if len({c["name"] for c in checks}) != len(checks):
                    final_exit = final_exit or 1
            except (ValueError, TypeError, KeyError):
                final_exit = final_exit or 1

    (out / "MANIFEST.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    result = {
        "phase": args.phase, "symbolExit": symbols.returncode, "compileExit": compile_exit,
        "runExit": runtime_exit, "wrapperExit": final_exit,
        "passed": cases.get("passed") if cases else None,
        "failed": cases.get("failed") if cases else None,
        "failedChecks": [c["name"] for c in cases["checks"] if not c["passed"]] if cases else None,
        "manifestSHA256": sha((out / "MANIFEST.json").read_bytes()),
        "casesSHA256": sha((out / "CASES.json").read_bytes()) if (out / "CASES.json").exists() else None,
    }
    (out / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(result, ensure_ascii=False))
    return final_exit

if __name__ == "__main__":
    sys.exit(main())
