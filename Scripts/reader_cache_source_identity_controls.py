#!/usr/bin/env python3
"""Run the complete original Reader cache method with explicit boundary spies.

The actual method, cache key, and cached payload declarations are copied without
rewriting. Foundation strings and attributed strings are real. Rendering, UIKit,
reader model, and task cancellation are explicit test boundaries. Optimized
cache microtiming is not a native Reader performance result.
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
    position = source.index("{", start) + 1
    depth = 1
    while depth:
        if source[position] == "{": depth += 1
        elif source[position] == "}": depth -= 1
        position += 1
    return source[start:position]


PRELUDE = r'''import Foundation

struct Annotation: Equatable { let id: Int }
struct SearchEvent { let id: UUID; let contentId: Int }
struct Book { let id: Int }
struct Model { var currentBook: Book? = Book(id: 1); var currentContentId = 11; var highlightTerms: [String]? }
struct Typography {
    var showHarakat = true
    var clickableAnnotation = true
    var fontName = "System"
    var fontSize: CGFloat = 20
    var lineHeight: Double = 1
}
final class CancellationBoundary { var count = 0; func cancel() { count += 1 } }
final class iOSCustomIbarotTextView {
    var attributedText = NSAttributedString(string: "")
    var invalidations = 0
    var layoutRequests = 0
    var layouts = 0
    func invalidateIntrinsicContentSize() { invalidations += 1 }
    func setNeedsLayout() { layoutRequests += 1 }
    func layoutIfNeeded() { layouts += 1 }
}

@MainActor final class CacheProbe {
    var text: String
    var annotations: [Annotation] = []
    var selectedSegmentRange: NSRange?
    var searchEvent: SearchEvent?
    var viewModel = Model()
    var state = Typography()
    var enhancedUnderline = false
    var isMultiLanguage = true
    var isImported = false
    var renderCount = 0
    let view = iOSCustomIbarotTextView()
    let coordinator = Coordinator()
    init(_ text: String) { self.text = text }
    struct Context { let coordinator: Coordinator }
    final class Coordinator {
        var lastRenderKey: RenderCacheKey?
        var lastRenderedContent: RenderedAttributedContent?
        var renderGeneration = 0
        let animationTask: CancellationBoundary? = CancellationBoundary()
    }
    // Explicit renderer boundary; the full original cache method calls this.
    private func renderAttributedContent(textView: iOSCustomIbarotTextView,
                                         context: Context,
                                         isSearchEventForThisContent: Bool) -> RenderedAttributedContent {
        renderCount += 1
        return .init(attributedString: NSMutableAttributedString(string: text), searchRanges: [])
    }
    func resolve() -> RenderedAttributedContent {
        resolveRenderedContent(textView: view, context: Context(coordinator: coordinator))
    }
'''

CHECKS = r'''
}
var passed = 0, failed = 0
@MainActor func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    if condition() { passed += 1; print("PASS " + name) }
    else { failed += 1; print("FAIL " + name) }
}

let same = CacheProbe("בראשית שׁ😀x")
let first = same.resolve()
check(same.renderCount == 1 && same.coordinator.renderGeneration == 1, "First load invokes the original renderer path")
check(same.view.invalidations == 1 && same.view.layouts == 1, "First load publishes native layout requests")
let reused = same.resolve()
check(first.attributedString === reused.attributedString, "Identical source retains exact cached attributed object")
check(same.renderCount == 1 && same.coordinator.renderGeneration == 1, "Identical source does not rerender")
check(same.coordinator.animationTask?.count == 1, "Cache hit does not cancel another animation")

for (name, older, newer) in [
    ("Hebrew", "\u{FB2A}😀x", "\u{05E9}\u{05C1}😀x"),
    ("Arabic", "\u{0622}x", "\u{0627}\u{0653}x"),
    ("Latin", "\u{00E9}x", "e\u{0301}x")
] {
    check(older == newer && older.utf16.count != newer.utf16.count, name + " canonical-equality / UTF16 control")
    let probe = CacheProbe(older)
    let old = probe.resolve()
    probe.text = newer
    let new = probe.resolve()
    check(new.attributedString.string.utf8.elementsEqual(newer.utf8), name + " cache publishes exact changed source")
    check(old.attributedString !== new.attributedString && probe.renderCount == 2, name + " change retires old cached object")
    check(probe.coordinator.renderGeneration == 2 && probe.view.invalidations == 2,
          name + " new source advances the original render lifetime")
}

let changed = CacheProbe("old words")
_ = changed.resolve(); changed.text = "new words"; _ = changed.resolve()
check(changed.renderCount == 2, "Ordinary changed text still rerenders")

let metadata = CacheProbe("text")
_ = metadata.resolve(); metadata.viewModel.currentBook = Book(id: 2); _ = metadata.resolve()
check(metadata.renderCount == 2, "New book still invalidates the cache")
metadata.annotations = [Annotation(id: 1)]; _ = metadata.resolve()
check(metadata.renderCount == 3, "Changed annotations still invalidate the cache")
metadata.selectedSegmentRange = NSRange(location: 0, length: 1); _ = metadata.resolve()
check(metadata.renderCount == 4, "Changed selected range still invalidates the cache")
metadata.state.fontSize = 24; _ = metadata.resolve()
check(metadata.renderCount == 5, "Typography change still invalidates the cache")
metadata.state.showHarakat = false; _ = metadata.resolve()
check(metadata.renderCount == 6, "Niqqud setting still invalidates the cache")

let search = CacheProbe("text")
_ = search.resolve(); search.searchEvent = SearchEvent(id: UUID(), contentId: 99); _ = search.resolve()
check(search.renderCount == 1, "A foreign-content search event does not invalidate current text")
search.searchEvent = SearchEvent(id: UUID(), contentId: 11); _ = search.resolve()
check(search.renderCount == 2, "Current-content search event still invalidates the cache")
search.coordinator.lastRenderedContent = nil; _ = search.resolve()
check(search.renderCount == 3, "A missing cached payload renders again")
search.coordinator.lastRenderKey = nil; _ = search.resolve()
check(search.renderCount == 4, "A missing cache key renders again")

// A bounded optimized cache-only measurement, not TextKit/native performance.
let largeText = String(repeating: "בראשית שׁ😀 original text\n", count: 16_384)
let large = CacheProbe(largeText)
let largeInitial = large.resolve()
large.text = String(decoding: Array(largeText.utf8), as: UTF8.self)
let iterations = 128
let start = Date.timeIntervalSinceReferenceDate
var latest = largeInitial
for _ in 0..<iterations { latest = large.resolve() }
let elapsed = Date.timeIntervalSinceReferenceDate - start
check(large.renderCount == 1 && large.coordinator.renderGeneration == 1, "Large unchanged source retains one render across 128 updates")
check(latest.attributedString === largeInitial.attributedString && large.view.layouts == 1,
      "Large unchanged source retains cached object and layout")
print("MICROTIMING source_utf8_bytes=\(largeText.utf8.count) iterations=\(iterations) elapsed_seconds=\(elapsed)")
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
    raw = args.source.read_bytes()
    source = raw.decode("utf-8")
    parts = {
        "method": declaration(source, "private func resolveRenderedContent("),
        "key": declaration(source, "struct RenderCacheKey:"),
        "payload": declaration(source, "struct RenderedAttributedContent {"),
    }
    helper = ""
    if args.text_ranges:
        parts["same_bytes"] = declaration(args.text_ranges.read_text(), "static func sameBytes(")
        helper = "import Foundation\nenum LibraryStudyTextRanges {\n" + parts["same_bytes"] + "\n}\n"
    if args.identity_source:
        parts["byte_identity"] = declaration(args.identity_source.read_text(), "enum SourceTextIdentity {")
        helper = "import Foundation\n" + parts["byte_identity"] + "\n" + helper
    program = helper + PRELUDE + "\n".join(value for name, value in parts.items() if name not in {"same_bytes", "byte_identity"}) + CHECKS
    args.output.mkdir(parents=True, exist_ok=True)
    swift = args.output / "main.swift"
    swift.write_text(program)
    binary = args.output / "cache-controls"
    command = [args.swiftc, "-O", "-swift-version", "6", "-Xfrontend", "-strict-concurrency=complete", str(swift), "-o", str(binary)]
    build = subprocess.run(command, capture_output=True, text=True, timeout=120)
    (args.output / "compile.log").write_text(build.stdout + build.stderr)
    receipt = {"at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
               "source_sha256": hashlib.sha256(raw).hexdigest(),
               "text_ranges_sha256": hashlib.sha256(args.text_ranges.read_bytes()).hexdigest() if args.text_ranges else None,
               "identity_source_sha256": hashlib.sha256(args.identity_source.read_bytes()).hexdigest() if args.identity_source else None,
               "bodies": {key: hashlib.sha256(value.encode()).hexdigest() for key, value in parts.items()},
               "generated_sha256": hashlib.sha256(program.encode()).hexdigest(),
               "command": command, "compile_exit": build.returncode,
               "boundaries": ["UIKit", "renderer", "reader model", "task cancellation"],
               "native_execution": False, "full_reader_performance": False}
    if build.returncode == 0:
        run = subprocess.run([str(binary)], capture_output=True, text=True, timeout=30)
        (args.output / "run.log").write_text(run.stdout + run.stderr)
        receipt.update(run_exit=run.returncode,
                       passed=sum(line.startswith("PASS ") for line in run.stdout.splitlines()),
                       failed=sum(line.startswith("FAIL ") for line in run.stdout.splitlines()),
                       microtiming=[line for line in run.stdout.splitlines() if line.startswith("MICROTIMING ")])
        print(run.stdout)
        print(run.stderr)
    else:
        print(build.stderr)
    (args.output / "RESULT.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps(receipt))
    return build.returncode or receipt.get("run_exit", 1)


if __name__ == "__main__":
    raise SystemExit(main())
