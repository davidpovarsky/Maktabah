#!/usr/bin/env python3
"""Check exact original cache admission and sameBytes bodies with named boundaries.

The sameBytes method, ArabicTextRenderer.render body, CleanedTextKey declaration,
and ProcessedArabicContent class are copied without edits. PlatformColor,
render-result/mapping models, BookPageCache storage, text processing and attributed
styling are explicit test boundaries. This is not full renderer/app acceptance.
The generated Foundation CLI also runs on Apple Swift without a simulator.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import platform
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

// Explicit boundaries: styling and mapping algorithms are not under test here.
enum PlatformColor { case header, alternate }
struct HonorificReplacementEvent { let oldRange: NSRange; let newLength: Int }
struct TextDeltaEvent { let oldRange: NSRange; let newLength: Int }
struct ArabicRenderResult {
    let sourceText: String
    let attributedString: NSAttributedString
    let replacementEvents: [HonorificReplacementEvent]
    let footnoteRanges: [NSRange]
    let harakatEvents: [TextDeltaEvent]
    let cleaningEvents: [TextDeltaEvent]
}
@MainActor final class BookPageCache {
    static let shared = BookPageCache()
    struct Slot: Hashable { let book: Int; let content: Int; let key: CleanedTextKey }
    var values: [Slot: ProcessedArabicContent] = [:]
    var writes = 0
    func getProcessed(bookId: Int, contentId: Int, key: CleanedTextKey) -> ProcessedArabicContent? {
        values[.init(book: bookId, content: contentId, key: key)]
    }
    func setProcessed(bookId: Int, contentId: Int, key: CleanedTextKey, content: ProcessedArabicContent) {
        writes += 1
        values[.init(book: bookId, content: contentId, key: key)] = content
    }
    func removeAll() { values.removeAll(); writes = 0 }
}
@MainActor final class RendererProbe {
    var builds = 0
    var stylingPasses = 0
    private func buildProcessedArabicContent(text: String, showHarakat: Bool,
                                            isMultiLanguage: Bool, isImported: Bool) -> ProcessedArabicContent {
        builds += 1
        return ProcessedArabicContent(sourceText: text, displayText: text,
                coloredRanges: [], footnoteRanges: [NSRange(location: 0, length: text.utf16.count)],
                replacementEvents: [], importedHeaderRanges: [], ligatureRanges: [],
                harakatEvents: [TextDeltaEvent(oldRange: NSRange(location: 0, length: text.utf16.count), newLength: text.utf16.count)],
                cleaningEvents: [])
    }
    private func createAttributedString(from content: ProcessedArabicContent,
                                        color: PlatformColor, isMultiLanguage: Bool) -> NSAttributedString {
        stylingPasses += 1
        return NSAttributedString(string: content.displayText)
    }
'''

CHECKS = r'''
}
var passed = 0, failed = 0
@MainActor func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    if condition() { passed += 1; print("PASS " + name) }
    else { failed += 1; print("FAIL " + name) }
}
let variants: [(String, String, String)] = [
    ("Hebrew presentation", "\u{FB2A}😀x", "\u{05E9}\u{05C1}😀x"),
    ("Hebrew niqqud reorder", "\u{05E9}\u{05C1}\u{05B8}", "\u{05E9}\u{05B8}\u{05C1}"),
    ("Arabic NFC/NFD", "\u{0622}x", "\u{0627}\u{0653}x"),
    ("Latin NFC/NFD", "\u{00E9}x", "e\u{0301}x")
]
for (name, older, newer) in variants {
    check(older == newer && older.hashValue == newer.hashValue, name + " canonical hash control")
    check(!LibraryStudyTextRanges.sameBytes(older, newer), name + " keeps distinct source byte identity")
    BookPageCache.shared.removeAll()
    let probe = RendererProbe()
    let old = probe.render(bookId: 1, contentId: 11, text: older, showHarakat: true)
    let new = probe.render(bookId: 1, contentId: 11, text: newer, showHarakat: true)
    check(new.sourceText.utf8.elementsEqual(newer.utf8), name + " inner cache returns current exact source")
    check(new.attributedString.string.utf8.elementsEqual(newer.utf8), name + " processing receives current source")
    check(probe.builds == 2 && BookPageCache.shared.writes == 2, name + " canonical hash collision replaces processed payload")
    check(new.harakatEvents.first?.oldRange.length == newer.utf16.count, name + " mapping payload belongs to current UTF16 source")
    _ = probe.render(bookId: 1, contentId: 11, text: newer, showHarakat: true)
    check(probe.builds == 2 && probe.stylingPasses == 3, name + " exact current payload is reused for styling")
    _ = old
}
let sameLengthA = variants[1].1, sameLengthB = variants[1].2
check(sameLengthA.utf8.count == sameLengthB.utf8.count && sameLengthA.utf16.count == sameLengthB.utf16.count,
      "Equal-length niqqud reordering cannot be detected by length alone")

for (name, lhs, rhs, expected) in [
    ("empty", "", "", true),
    ("empty mismatch", "", "a", false),
    ("ASCII equal", "same", "same", true),
    ("ASCII mismatch", "same", "sane", false),
    ("embedded NUL equal", "a\0b", "a\0b", true),
    ("embedded NUL mismatch", "a\0b", "a\0c", false),
    ("embedded NUL suffix", "a", "a\0", false),
    ("emoji equal", "👩🏽‍💻😀", "👩🏽‍💻😀", true),
    ("emoji mismatch", "👩🏽‍💻😀", "👩🏽‍💻😃", false)
] {
    check(LibraryStudyTextRanges.sameBytes(lhs, rhs) == expected, "Byte helper " + name)
}

// NSString can retain non-contiguous UTF16 storage on Apple platforms.
var foreignViews = 0
for (name, native) in [("Hebrew", variants[0].2), ("NUL", "א\0ב😀"),
                       ("long", String(repeating: "שָׁ😀\0", count: 4096))] {
    let units = Array(native.utf16)
    let object = units.withUnsafeBufferPointer { NSString(characters: $0.baseAddress!, length: $0.count) }
    let foreign = object as String
    let available = foreign.utf8.withContiguousStorageIfAvailable { _ in true } ?? false
    if !available { foreignViews += 1 }
    print("STORAGE \(name) bridged_contiguous_utf8=\(available)")
    check(LibraryStudyTextRanges.sameBytes(native, foreign), "NSString " + name + " identical bytes")
    check(!LibraryStudyTextRanges.sameBytes(foreign, native + "x"), "NSString " + name + " changed suffix")
}
let reorderedUnits = Array(variants[1].1.utf16)
let reorderedObject = reorderedUnits.withUnsafeBufferPointer { NSString(characters: $0.baseAddress!, length: $0.count) }
check(!LibraryStudyTextRanges.sameBytes(reorderedObject as String, variants[1].2),
      "NSString canonical equivalent with equal length remains different")
print("STORAGE noncontiguous_bridged_cases=\(foreignViews)")

// Force an arbitrary hash collision through the explicit cache boundary, while
// leaving the complete original render admission method and key unchanged.
BookPageCache.shared.removeAll()
let collision = RendererProbe()
let wanted = "current text"
let key = CleanedTextKey(showHarakat: true, isMultiLanguage: false, isImported: false, textHash: wanted.hashValue)
let wrong = ProcessedArabicContent(sourceText: "stale payload", displayText: "stale payload",
    coloredRanges: [], footnoteRanges: [], replacementEvents: [], importedHeaderRanges: [], ligatureRanges: [])
BookPageCache.shared.setProcessed(bookId: 5, contentId: 6, key: key, content: wrong)
let replaced = collision.render(bookId: 5, contentId: 6, text: wanted, showHarakat: true)
check(replaced.sourceText.utf8.elementsEqual(wanted.utf8) && collision.builds == 1,
      "Arbitrary hash collision cannot admit an unrelated processed source")
check(BookPageCache.shared.getProcessed(bookId: 5, contentId: 6, key: key) !== wrong,
      "Rejected cached payload is replaced at the original cache slot")

BookPageCache.shared.removeAll()
let normal = RendererProbe()
_ = normal.render(bookId: 1, contentId: 2, text: "exact", showHarakat: true)
_ = normal.render(bookId: 1, contentId: 2, text: "exact", highlightColor: .alternate, showHarakat: true)
check(normal.builds == 1 && normal.stylingPasses == 2, "Color-only refresh reuses exact processing")
_ = normal.render(bookId: 1, contentId: 2, text: "exact", showHarakat: false)
check(normal.builds == 2, "Niqqud option still partitions processing cache")
_ = normal.render(bookId: 1, contentId: 3, text: "exact", showHarakat: false)
check(normal.builds == 3, "Content identity still partitions processing cache")
_ = normal.render(bookId: 2, contentId: 3, text: "exact", showHarakat: false)
check(normal.builds == 4, "Book identity still partitions processing cache")
_ = normal.render(text: "exact", showHarakat: true)
_ = normal.render(text: "exact", showHarakat: true)
check(normal.builds == 6, "Missing book/content retains original uncached path")

// Optimized helper-only microtiming, not TextKit/Reader app performance.
let large = String(repeating: "בראשית שׁ😀 original text\n", count: 16_384)
let equalCopy = String(decoding: Array(large.utf8), as: UTF8.self)
let rounds = 128
var accepted = 0
let began = Date.timeIntervalSinceReferenceDate
for _ in 0..<rounds { if LibraryStudyTextRanges.sameBytes(large, equalCopy) { accepted += 1 } }
let elapsed = Date.timeIntervalSinceReferenceDate - began
check(accepted == rounds, "Large distinct buffers retain exact equality")
check(LibraryStudyTextRanges.sameBytes(large, large), "Large shared buffer retains exact equality")
check(!LibraryStudyTextRanges.sameBytes(large, equalCopy + "x"), "Large buffer length mismatch is rejected")
print("MICROTIMING helper_source_utf8_bytes=\(large.utf8.count) iterations=\(rounds) elapsed_seconds=\(elapsed)")
print("RESULT passed=\(passed) failed=\(failed)")
exit(failed == 0 ? 0 : 1)
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--text-ranges", type=Path, required=True)
    parser.add_argument("--identity-source", type=Path)
    parser.add_argument("--renderer", type=Path, required=True)
    parser.add_argument("--key", type=Path, required=True)
    parser.add_argument("--processed", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--swiftc", default=shutil.which("swiftc"))
    args = parser.parse_args()
    inputs = {name: getattr(args, name).read_bytes() for name in ["text_ranges", "renderer", "key", "processed"]}
    parts = {
        "same_bytes": declaration(inputs["text_ranges"].decode(), "static func sameBytes("),
        "render": declaration(inputs["renderer"].decode(), "func render("),
        "key": declaration(inputs["key"].decode(), "struct CleanedTextKey:"),
        "processed": declaration(inputs["processed"].decode(), "final class ProcessedArabicContent"),
    }
    identity = ""
    if args.identity_source:
        inputs["identity_source"] = args.identity_source.read_bytes()
        parts["byte_identity"] = declaration(inputs["identity_source"].decode(), "enum SourceTextIdentity {")
        identity = parts["byte_identity"] + "\n"
    program = ("import Foundation\n" + identity + "enum LibraryStudyTextRanges {\n" + parts["same_bytes"] + "\n}\n"
               + parts["key"] + "\n" + parts["processed"] + "\n" + PRELUDE + parts["render"] + CHECKS)
    args.output.mkdir(parents=True, exist_ok=True)
    swift = args.output / "main.swift"
    swift.write_text(program)
    binary = args.output / "processed-cache-controls"
    command = [args.swiftc, "-O", "-swift-version", "6", "-Xfrontend", "-strict-concurrency=complete", str(swift), "-o", str(binary)]
    build = subprocess.run(command, capture_output=True, text=True, timeout=120)
    (args.output / "compile.log").write_text(build.stdout + build.stderr)
    receipt = {"at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
               "inputs": {name: hashlib.sha256(raw).hexdigest() for name, raw in inputs.items()},
               "bodies": {name: hashlib.sha256(body.encode()).hexdigest() for name, body in parts.items()},
               "generated_sha256": hashlib.sha256(program.encode()).hexdigest(),
               "command": command, "compile_exit": build.returncode, "platform": platform.platform(),
               "boundaries": ["PlatformColor", "render result and mapping models", "BookPageCache storage", "processing", "styling"],
               "full_renderer_acceptance": False, "full_reader_performance": False}
    if build.returncode == 0:
        run = subprocess.run([str(binary)], capture_output=True, text=True, timeout=30)
        (args.output / "run.log").write_text(run.stdout + run.stderr)
        receipt.update(run_exit=run.returncode,
                       passed=sum(line.startswith("PASS ") for line in run.stdout.splitlines()),
                       failed=sum(line.startswith("FAIL ") for line in run.stdout.splitlines()),
                       storage=[line for line in run.stdout.splitlines() if line.startswith("STORAGE ")],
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
