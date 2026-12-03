#!/usr/bin/env python3
"""Exercise exact Study renderer admission bodies with explicit boundary doubles.

This portable Swift regression validates source-byte ownership, cache admission,
and annotation/selection callback fences. UIKit, rendering, range mapping, and
model types are doubles; it does not establish native drawing or app acceptance.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import shutil
import subprocess


def declaration(source, marker):
    if source.count(marker) != 1:
        raise ValueError(f"Expected one declaration: {marker}")
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 1
    end = opening + 1
    while depth:
        if source[end] == "{":
            depth += 1
        elif source[end] == "}":
            depth -= 1
        end += 1
    return source[start:end]


PRELUDE = r'''import Foundation

// Explicit boundary doubles. The tested production bodies are inserted below.
typealias TextLocator = String
extension String { var persistenceKey: String { self } }
struct Annotation: Equatable { let id: Int }
enum LibraryTextDirection: Equatable { case natural }
enum AnnotationMode { case highlight }
struct UIColor {}
struct MappedSelection { let sourceRange: NSRange; let fullSourceText: String }
struct ClosureRangeMappingProvider {
    let map: (NSRange) -> NSRange
    init(_ map: @escaping (NSRange) -> NSRange) { self.map = map }
}
enum MappingOutcome { case success(MappedSelection), failure }
struct ReaderSelectionRangeMapper {
    func mapSelection(displayedRange: NSRange, sourceText: String,
                      displayedText: String, segmentIdentifier: String,
                      mappingProvider: ClosureRangeMappingProvider) -> MappingOutcome {
        .success(MappedSelection(sourceRange: mappingProvider.map(displayedRange), fullSourceText: sourceText))
    }
}
struct ArabicRenderResult {
    let sourceText: String
    func remapSourceRange(_ range: NSRange) -> NSRange { range }
}
final class UITextView {
    var selectedRange = NSRange(location: 0, length: 1)
    var text: String
    init(_ text: String) { self.text = text }
}

struct LibraryStudyTextBlock {
    var locator: TextLocator
    var text: String
    var onAddAnnotation: ((TextLocator, NSRange, AnnotationMode, String, UIColor) -> Void)?
'''

COORDINATOR = r'''
}
@MainActor final class Coordinator {
    var parent: LibraryStudyTextBlock
    var lastKey: LibraryStudyTextBlock.RenderKey?
    var renderResult: ArabicRenderResult?
    var probeRenders = 0
    var probeSameDocument = false
    init(_ text: String, locator: String = "otzaria:book:1:line:1") {
        parent = LibraryStudyTextBlock(locator: locator, text: text)
        renderResult = ArabicRenderResult(sourceText: text)
    }
'''

CHECKS = r'''
    func callbackIsCurrent(_ locator: TextLocator, text: String) -> Bool {
        isCurrent(locator, text: text)
    }
}

func key(_ text: String, locator: String = "otzaria:book:1:line:1", size: CGFloat = 20) -> LibraryStudyTextBlock.RenderKey {
    .init(locator: locator, text: text, fontName: "System", sourceFontSize: size,
          requestedFontSize: nil, lineHeight: 1, showHarakat: true,
          clickableAnnotations: true, enhancedUnderline: false, annotations: [],
          selectedRange: nil, highlightTerms: [], direction: .natural, sizeCategory: "large")
}

var passed = 0, failed = 0
@MainActor func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    if condition() { passed += 1; print("PASS " + name) }
    else { failed += 1; print("FAIL " + name) }
}

let composed = "\u{FB2A}😀x"
let decomposed = "\u{05E9}\u{05C1}😀x"
check(composed == decomposed, "Hebrew control: Swift regards canonical forms as equal")
check(composed.utf16.count != decomposed.utf16.count, "Hebrew control: source UTF16 offsets differ")
check(key(composed) == key(decomposed), "Original synthesized render key alone is canonically equal")

let cache = Coordinator(composed)
cache.lastKey = key(composed)
cache.parent.text = decomposed
recordRenderDecision(coordinator: cache, text: decomposed, locator: cache.parent.locator, key: key(decomposed))
check(cache.probeRenders == 1, "Canonical Hebrew change schedules actual rerender")
let reflow = Coordinator(composed)
reflow.lastKey = key(composed)
reflow.parent.text = decomposed
recordRenderDecision(coordinator: reflow, text: decomposed, locator: reflow.parent.locator, key: key(decomposed, size: 24))
check(reflow.probeRenders == 1 && !reflow.probeSameDocument, "Canonical Hebrew reflow does not reuse old selection offsets")

let exact = Coordinator(composed)
exact.lastKey = key(composed)
recordRenderDecision(coordinator: exact, text: composed, locator: exact.parent.locator, key: key(composed))
check(exact.probeRenders == 0, "Byte-identical render cache remains reusable")
recordRenderDecision(coordinator: exact, text: composed, locator: exact.parent.locator, key: key(composed, size: 24))
check(exact.probeRenders == 1 && exact.probeSameDocument, "Typography change preserves exact-document selection")

let newDocument = Coordinator(composed)
newDocument.lastKey = key(composed)
recordRenderDecision(coordinator: newDocument, text: composed, locator: "otzaria:book:2:line:1", key: key(composed, locator: "otzaria:book:2:line:1"))
check(newDocument.probeRenders == 1 && !newDocument.probeSameDocument, "Different locator rerenders and retires selection")
let first = Coordinator(composed)
recordRenderDecision(coordinator: first, text: composed, locator: first.parent.locator, key: key(composed))
check(first.probeRenders == 1 && !first.probeSameDocument, "Initial document still renders")
let changed = Coordinator("old words")
changed.lastKey = key("old words")
recordRenderDecision(coordinator: changed, text: "new words", locator: changed.parent.locator, key: key("new words"))
check(changed.probeRenders == 1 && !changed.probeSameDocument, "Ordinary changed text still rerenders and retires old selection")

for (name, older, newer) in [
    ("Hebrew", composed, decomposed),
    ("Arabic", "\u{0622}x", "\u{0627}\u{0653}x"),
    ("Latin", "\u{00E9}x", "e\u{0301}x")
] {
    let pane = Coordinator(newer)
    pane.renderResult = ArabicRenderResult(sourceText: older)
    check(pane.mappedSelection(in: UITextView(older)) == nil, name + " old render cannot publish selection into changed source")
    check(!pane.callbackIsCurrent(pane.parent.locator, text: older), name + " captured callback cannot cross canonical source change")
    pane.renderResult = ArabicRenderResult(sourceText: newer)
    check(!pane.callbackIsCurrent(pane.parent.locator, text: older), name + " old menu cannot run after new render")
    check(pane.callbackIsCurrent(pane.parent.locator, text: newer), name + " current exact source keeps callback")
    check(pane.mappedSelection(in: UITextView(newer)) != nil, name + " current exact source keeps selection")
}

let annotation = Coordinator(decomposed)
annotation.renderResult = ArabicRenderResult(sourceText: composed)
var annotations = 0
annotation.parent.onAddAnnotation = { _, _, _, _, _ in annotations += 1 }
annotation.addAnnotation(range: NSRange(location: 1, length: 2), source: composed, mode: .highlight, color: UIColor())
check(annotations == 0, "Old UTF16 emoji range cannot annotate changed Hebrew source")
annotations = 0
annotation.renderResult = ArabicRenderResult(sourceText: decomposed)
annotation.addAnnotation(range: NSRange(location: 2, length: 2), source: decomposed, mode: .highlight, color: UIColor())
check(annotations == 1, "Exact current emoji range is admitted")
annotation.addAnnotation(range: NSRange(location: 2, length: 100), source: decomposed, mode: .highlight, color: UIColor())
check(annotations == 1, "Out-of-bounds annotation remains rejected")
annotation.addAnnotation(range: NSRange(location: 3, length: 1), source: decomposed, mode: .highlight, color: UIColor())
check(annotations == 1, "Split-surrogate annotation remains rejected")
check(!annotation.callbackIsCurrent("otzaria:book:2:line:1", text: decomposed), "Foreign locator callback remains rejected")
print("RESULT passed=\(passed) failed=\(failed)")
exit(failed == 0 ? 0 : 1)
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--text-ranges", type=Path)
    parser.add_argument("--identity-source", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--swiftc", default=shutil.which("swiftc"))
    args = parser.parse_args()
    if not args.swiftc:
        raise RuntimeError("swiftc unavailable")
    source_bytes = args.source.read_bytes()
    source = source_bytes.decode("utf-8")
    parts = {
        "valid": declaration(source, "static func valid("),
        "key": declaration(source, "struct RenderKey:"),
        "selection": declaration(source, "func mappedSelection("),
        "annotation": declaration(source, "func addAnnotation("),
        "current": declaration(source, "private func isCurrent("),
    }
    start_marker = ("        let sameSource =" if "        let sameSource =" in source
                    else "        guard coordinator.lastKey != key")
    start = source.index(start_marker)
    end = source.index("        let previousSelection", start)
    parts["cache_admission"] = source[start:end]
    helper = ""
    if args.text_ranges:
        parts["same_bytes"] = declaration(args.text_ranges.read_text(), "static func sameBytes(")
        helper = "import Foundation\nenum LibraryStudyTextRanges {\n" + parts["same_bytes"] + "\n}\n"
    if args.identity_source:
        parts["byte_identity"] = declaration(args.identity_source.read_text(), "enum SourceTextIdentity {")
        helper = "import Foundation\n" + parts["byte_identity"] + "\n" + helper
    program = (helper + PRELUDE + parts["valid"] + "\n" + parts["key"] + COORDINATOR
               + parts["selection"] + "\n" + parts["annotation"] + "\n"
               + parts["current"] + "\n"
               + "}\n@MainActor func recordRenderDecision(coordinator: Coordinator, text: String, locator: TextLocator, key: LibraryStudyTextBlock.RenderKey) {\n"
               + parts["cache_admission"] + "\ncoordinator.probeRenders += 1\ncoordinator.probeSameDocument = sameDocument\n}\n"
               + "extension Coordinator {\n" + CHECKS)
    args.output.mkdir(parents=True, exist_ok=True)
    main_swift = args.output / "main.swift"
    main_swift.write_text(program, encoding="utf-8")
    binary = args.output / "identity-controls"
    command = [args.swiftc, "-swift-version", "6", "-Xfrontend", "-strict-concurrency=complete", str(main_swift), "-o", str(binary)]
    build = subprocess.run(command, capture_output=True, text=True, timeout=120)
    (args.output / "compile.log").write_text(build.stdout + build.stderr)
    receipt = {
        "at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "source_sha256": hashlib.sha256(source_bytes).hexdigest(),
        "text_ranges_sha256": hashlib.sha256(args.text_ranges.read_bytes()).hexdigest() if args.text_ranges else None,
        "identity_source_sha256": hashlib.sha256(args.identity_source.read_bytes()).hexdigest() if args.identity_source else None,
        "bodies": {name: hashlib.sha256(body.encode()).hexdigest() for name, body in parts.items()},
        "generated_sha256": hashlib.sha256(program.encode()).hexdigest(),
        "command": command, "compile_exit": build.returncode,
        "boundaries": ["UIKit", "renderer", "range mapper", "reader model"],
        "native_execution": False, "full_application_acceptance": False,
    }
    if build.returncode == 0:
        run = subprocess.run([str(binary)], capture_output=True, text=True, timeout=30)
        (args.output / "run.log").write_text(run.stdout + run.stderr)
        receipt.update(run_exit=run.returncode,
                       passed=sum(line.startswith("PASS ") for line in run.stdout.splitlines()),
                       failed=sum(line.startswith("FAIL ") for line in run.stdout.splitlines()))
        print(run.stdout)
        print(run.stderr)
    else:
        print(build.stderr)
    (args.output / "RESULT.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps(receipt))
    return build.returncode or receipt.get("run_exit", 1)


if __name__ == "__main__":
    raise SystemExit(main())
