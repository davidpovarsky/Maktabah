#!/usr/bin/env python3
"""Exercise original formatter and generic copy control flow on bounded data.

All seven production files are bound to their exact bytes. The sole ancillary
NSPasteboard.general expression in the test copy is replaced by an explicit
memory endpoint, with exact inverse equality; both formatter algorithms and
every other source byte are unchanged. The real locale policy is exercised.
The alert endpoint and table selection inputs are declared memory ports.
No native clipboard/IPC, foreground window, HID, provider, database or app
acceptance is claimed. Retained earlier named-board attempts are setup failures.
"""

import argparse
import hashlib
import json
import pathlib
import platform
import plistlib
import subprocess
import sys
import time

PRODUCT = "Source/Features/Search/Models/CopyableResult.swift"
SOURCES = [
    PRODUCT,
    "Source/Features/Search/Models/SearchResultItem.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/Features/Narrator/Models/TarjamahResult.swift",
    "Source/Features/Narrator/Models/TarjamahMen.swift",
    "Source/Extensions/NSAttributedString+Archiving.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
]

ENDPOINT_LOOKUP = "let pasteboard = NSPasteboard.general"
ENDPOINT_REPLACEMENT = "let pasteboard = ClipboardEndpoint.shared"

# Independent ordered inventory, frozen before executing either product version.
# It is not inferred from runtime output or from the Swift fixture declarations.
EXPECTED_ORDERED_NAMES = [
    "qualified.process-language",
    "qualified.actual-original-locale-policy",
    "qualified.memory-endpoint-identity",
    "qualified.memory-endpoint-getter",
    "qualified.memory-endpoint-clear",
    "qualified.memory-endpoint-roundtrip",
    "generic.archive-otzaria", "concrete-original.archive-otzaria",
    "generic.archive-sefaria", "concrete-original.archive-sefaria",
    "generic.embedded-locator", "concrete-original.embedded-locator",
    "generic.zayit-locator", "concrete-original.zayit-locator",
    "generic.arabic-title-canonical", "concrete-original.arabic-title-canonical",
    "generic.unicode-source-and-body", "concrete-original.unicode-source-and-body",
    "generic.nonempty-space-reference", "concrete-original.nonempty-space-reference",
    "generic.unresolved-snippet", "concrete-original.unresolved-snippet",
    "generic.legacy-latin", "generic.legacy-hebrew", "generic.legacy-arabic",
    "generic.legacy-page-only", "generic.legacy-part-only", "generic.legacy-arabic-missing-part",
    "generic.canonical-nil-reference", "generic.canonical-empty-reference", "generic.locator-nil-reference",
    "generic.stray-reference-without-backend", "generic.archive-case-boundary",
    "generic.legacy-zero-coordinates", "generic.legacy-arabic-zero-coordinates", "generic.legacy-no-coordinates",
    "concrete-legacy-remains-arabic", "canonical-nil-concrete-remains-hebrew", "unresolved-snippet-remains-unresolved",
    "array.sorted-indices.value", "array.sorted-indices.endpoint-getter-once",
    "array.duplicate-indices.value", "array.duplicate-indices.endpoint-getter-once",
    "array.out-of-range-skip.value", "array.out-of-range-skip.endpoint-getter-once",
    "array.empty-selection.value", "array.empty-selection.endpoint-getter-once",
    "tarjamah.generic-hebrew", "tarjamah.generic-arabic",
    "tarjamah.original-array.value", "tarjamah.original-array.endpoint-getter-once",
    "route.selected-only.value", "route.selected-only.endpoint-getter-count", "route.selected-only.alert-count",
    "route.clicked-unselected.value", "route.clicked-unselected.endpoint-getter-count", "route.clicked-unselected.alert-count",
    "route.clicked-selected.value", "route.clicked-selected.endpoint-getter-count", "route.clicked-selected.alert-count",
    "route.clicked-only.value", "route.clicked-only.endpoint-getter-count", "route.clicked-only.alert-count",
    "route.clicked-out-of-range.value", "route.clicked-out-of-range.endpoint-getter-count", "route.clicked-out-of-range.alert-count",
    "route.selected-out-of-range.value", "route.selected-out-of-range.endpoint-getter-count", "route.selected-out-of-range.alert-count",
    "route.no-selection.value", "route.no-selection.endpoint-getter-count", "route.no-selection.alert-count",
    "route.alert-values-present",
    "qualified.no-window-after-routes", "qualified.inactive-after-routes",
]
assert len(EXPECTED_ORDERED_NAMES) == len(set(EXPECTED_ORDERED_NAMES)) == 75

SWIFT = r"""
import AppKit
import Foundation
import Darwin

// Explicit ancillary memory endpoint. This is not an NSPasteboard substitute
// in the app and makes no native clipboard or interprocess durability claim.
// The single test-only source substitution is bound and reversed by the runner.
final class ClipboardEndpoint: @unchecked Sendable {
    private static let instance = ClipboardEndpoint()
    private var value: String?
    private(set) var getterCalls: UInt = 0
    static var shared: ClipboardEndpoint {
        precondition(Thread.isMainThread)
        instance.getterCalls += 1
        return instance
    }
    static func inspect() -> ClipboardEndpoint { instance }
    @discardableResult func clearContents() -> Int {
        precondition(Thread.isMainThread)
        value = nil
        return 0
    }
    @discardableResult func setString(_ text: String, forType type: NSPasteboard.PasteboardType) -> Bool {
        precondition(Thread.isMainThread && type == .string)
        value = text
        return true
    }
    func string(forType type: NSPasteboard.PasteboardType) -> String? {
        precondition(Thread.isMainThread && type == .string)
        return value
    }
}

// The real original copyResults body is compiled from CopyableResult.swift.
// Its application alert endpoint records values instead of opening a dialog.
@MainActor final class ReusableFunc {
    static var alerts: [(String, String)] = []
    static func showAlert(title: String, message: String) {
        alerts.append((title, message))
    }
}

// Selection and clicked-row input port only; no mouse event or native selection
// lifecycle is claimed. The original copyResults reads these exact properties.
@MainActor final class SelectionTable: NSTableView {
    var fixtureClickedRow = -1
    var fixtureSelectedRows = IndexSet()
    override var clickedRow: Int { fixtureClickedRow }
    override var selectedRowIndexes: IndexSet { fixtureSelectedRows }
}

private struct Check: Encodable {
    let name: String
    let actual: String
    let expected: String
    var passed: Bool { actual == expected }
    enum CodingKeys: String, CodingKey { case name, actual, expected, passed }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(actual, forKey: .actual)
        try c.encode(expected, forKey: .expected)
        try c.encode(passed, forKey: .passed)
    }
}

private struct Receipt: Encodable {
    let locale: String
    let preferredLanguages: [String]
    let bundleLanguages: [String]
    let endpoint: String
    let checks: [Check]
    let setupError: String?
    let activationPolicy: Int
    let active: Bool
    let windowCount: Int
}

private struct Fixture {
    let name: String
    let item: SearchResultItem
    let english: String
    let hebrew: String
    let canonicalConcrete: String?
}

@main @MainActor
struct CopyDispatchControls {
    private static var checks: [Check] = []

    static func equal<T: Equatable>(_ name: String, _ actual: T, _ expected: T) {
        checks.append(Check(name: name, actual: String(describing: actual), expected: String(describing: expected)))
    }

    static func generic<T: CopyableResult>(_ value: T) -> String {
        value.formatForClipboard()
    }

    static func make(_ archive: String, _ title: String, _ page: Int = 12, _ part: Int = 2,
                     _ text: String? = "body", _ locator: TextLocator? = nil,
                     _ reference: String? = nil) -> SearchResultItem {
        SearchResultItem(archive: archive, tableName: "fixture", bookId: 7,
                         bookTitle: title, page: page, part: part,
                         attributedText: text.map { NSAttributedString(string: $0) },
                         backendLocator: locator, locationDisplayText: reference)
    }

    private static func fixtures() -> [Fixture] {
        let embedded = TextLocator(backend: .sefariaEmbedded, workKey: "Genesis",
                                   position: .canonicalRef("Genesis 1:3"))
        let otzaria = TextLocator(backend: .otzaria, workKey: "Berakhot",
                                  position: .legacyLine(41))
        return [
            Fixture(name: "archive-otzaria", item: make("Otzaria", "ברכות", 12, 2, "body", nil, "ברכות ב ע״א"),
                    english: "ברכות - ברכות ב ע״א\nbody\n\n", hebrew: "ברכות - ברכות ב ע״א\nbody\n\n",
                    canonicalConcrete: "ברכות - ברכות ב ע״א\nbody\n\n"),
            Fixture(name: "archive-sefaria", item: make("Sefaria", "Genesis", 12, 2, "body", nil, "Genesis 1:3"),
                    english: "Genesis - Genesis 1:3\nbody\n\n", hebrew: "Genesis - Genesis 1:3\nbody\n\n",
                    canonicalConcrete: "Genesis - Genesis 1:3\nbody\n\n"),
            Fixture(name: "embedded-locator", item: make("Embedded", "Genesis", 12, 2, "body", embedded, "בראשית א:ג"),
                    english: "Genesis - בראשית א:ג\nbody\n\n", hebrew: "Genesis - בראשית א:ג\nbody\n\n",
                    canonicalConcrete: "Genesis - בראשית א:ג\nbody\n\n"),
            Fixture(name: "zayit-locator", item: make("Zayit", "ברכות", 12, 2, "body", otzaria, "קטע 41"),
                    english: "ברכות - קטע 41\nbody\n\n", hebrew: "ברכות - קטע 41\nbody\n\n",
                    canonicalConcrete: "ברכות - קטע 41\nbody\n\n"),
            Fixture(name: "arabic-title-canonical", item: make("0", "كتاب", 12, 2, "متن", otzaria, "ברכות ב ע״א"),
                    english: "كتاب - ברכות ב ע״א\nمتن\n\n", hebrew: "كتاب - ברכות ב ע״א\nمتن\n\n",
                    canonicalConcrete: "كتاب - ברכות ב ע״א\nمتن\n\n"),
            Fixture(name: "unicode-source-and-body", item: make("Otzaria", "א׳😀", 12, 2, "שָׁלוֹם\nالعربية é 𐌀😀", nil, "§ א:ג · 𐌀😀"),
                    english: "א׳😀 - § א:ג · 𐌀😀\nשָׁלוֹם\nالعربية é 𐌀😀\n\n", hebrew: "א׳😀 - § א:ג · 𐌀😀\nשָׁלוֹם\nالعربية é 𐌀😀\n\n",
                    canonicalConcrete: "א׳😀 - § א:ג · 𐌀😀\nשָׁלוֹם\nالعربية é 𐌀😀\n\n"),
            Fixture(name: "nonempty-space-reference", item: make("Otzaria", "Book", 12, 2, "body", nil, " "),
                    english: "Book -  \nbody\n\n", hebrew: "Book -  \nbody\n\n",
                    canonicalConcrete: "Book -  \nbody\n\n"),
            Fixture(name: "unresolved-snippet", item: make("Sefaria", "Genesis", 12, 2, nil, nil, "Genesis 1:3"),
                    english: "Genesis - Genesis 1:3\n\n\n", hebrew: "Genesis - Genesis 1:3\n\n\n",
                    canonicalConcrete: "Genesis - Genesis 1:3\n\n\n"),
            Fixture(name: "legacy-latin", item: make("0", "Book"),
                    english: "Book - vol. 2 • p. 12\nbody\n\n", hebrew: "Book - כרך: 2 • עמ': 12\nbody\n\n", canonicalConcrete: nil),
            Fixture(name: "legacy-hebrew", item: make("0", "ספר"),
                    english: "ספר - vol. 2 • p. 12\nbody\n\n", hebrew: "ספר - כרך: 2 • עמ': 12\nbody\n\n", canonicalConcrete: nil),
            Fixture(name: "legacy-arabic", item: make("0", "كتاب"),
                    english: "كتاب - ج: ٢ • ص: ١٢\nbody\n\n", hebrew: "كتاب - ج: ٢ • ص: ١٢\nbody\n\n", canonicalConcrete: nil),
            Fixture(name: "legacy-page-only", item: make("0", "Book", 12, -1),
                    english: "Book - p. 12\nbody\n\n", hebrew: "Book - עמ': 12\nbody\n\n", canonicalConcrete: nil),
            Fixture(name: "legacy-part-only", item: make("0", "Book", -1, 2),
                    english: "Book - vol. 2\nbody\n\n", hebrew: "Book - כרך: 2\nbody\n\n", canonicalConcrete: nil),
            Fixture(name: "legacy-arabic-missing-part", item: make("0", "كتاب", 12, -1),
                    english: "كتاب\nbody\n\n", hebrew: "كتاب\nbody\n\n", canonicalConcrete: nil),
            Fixture(name: "canonical-nil-reference", item: make("Otzaria", "Book"),
                    english: "Book - vol. 2 • p. 12\nbody\n\n", hebrew: "Book - כרך: 2 • עמ': 12\nbody\n\n", canonicalConcrete: nil),
            Fixture(name: "canonical-empty-reference", item: make("Sefaria", "Book", 12, 2, "body", nil, ""),
                    english: "Book - vol. 2 • p. 12\nbody\n\n", hebrew: "Book - כרך: 2 • עמ': 12\nbody\n\n", canonicalConcrete: nil),
            Fixture(name: "locator-nil-reference", item: make("Embedded", "Book", 12, 2, "body", embedded),
                    english: "Book - vol. 2 • p. 12\nbody\n\n", hebrew: "Book - כרך: 2 • עמ': 12\nbody\n\n", canonicalConcrete: nil),
            Fixture(name: "stray-reference-without-backend", item: make("0", "Book", 12, 2, "body", nil, "ignored"),
                    english: "Book - vol. 2 • p. 12\nbody\n\n", hebrew: "Book - כרך: 2 • עמ': 12\nbody\n\n", canonicalConcrete: nil),
            Fixture(name: "archive-case-boundary", item: make("otzaria", "Book", 12, 2, "body", nil, "ignored"),
                    english: "Book - vol. 2 • p. 12\nbody\n\n", hebrew: "Book - כרך: 2 • עמ': 12\nbody\n\n", canonicalConcrete: nil),
            Fixture(name: "legacy-zero-coordinates", item: make("0", "Book", 0, 0),
                    english: "Book\nbody\n\n", hebrew: "Book\nbody\n\n", canonicalConcrete: nil),
            Fixture(name: "legacy-arabic-zero-coordinates", item: make("0", "كتاب", 0, 0),
                    english: "كتاب - ج: ٠ • ص: ٠\nbody\n\n", hebrew: "كتاب - ج: ٠ • ص: ٠\nbody\n\n", canonicalConcrete: nil),
            Fixture(name: "legacy-no-coordinates", item: make("0", "Book", -1, -1),
                    english: "Book\nbody\n\n", hebrew: "Book\nbody\n\n", canonicalConcrete: nil),
        ]
    }

    static func seed(_ board: ClipboardEndpoint) {
        board.clearContents()
        precondition(board.setString("untouched", forType: .string))
    }

    static func array<T: CopyableResult>(_ name: String, _ values: [T], _ rows: IndexSet,
                                         _ expected: String, _ board: ClipboardEndpoint) {
        seed(board)
        let calls = board.getterCalls
        values.copyToClipboard(at: rows)
        equal(name + ".value", board.string(forType: .string) ?? "<nil>", expected)
        equal(name + ".endpoint-getter-once", board.getterCalls - calls, 1)
    }

    static func route(_ name: String, _ values: [SearchResultItem], _ clicked: Int,
                      _ rows: IndexSet, _ expected: String, _ getterCalls: UInt,
                      _ alertCount: Int, _ board: ClipboardEndpoint, _ table: SelectionTable) {
        seed(board)
        ReusableFunc.alerts = []
        table.fixtureClickedRow = clicked
        table.fixtureSelectedRows = rows
        let calls = board.getterCalls
        ReusableFunc.copyResults(values, tableView: table)
        equal(name + ".value", board.string(forType: .string) ?? "<nil>", expected)
        equal(name + ".endpoint-getter-count", board.getterCalls - calls, getterCalls)
        equal(name + ".alert-count", ReusableFunc.alerts.count, alertCount)
    }

    static func main() throws {
        let args = CommandLine.arguments
        guard let li = args.firstIndex(of: "--locale"), let ri = args.firstIndex(of: "--receipt"),
              args.indices.contains(li + 1), args.indices.contains(ri + 1) else { exit(2) }
        let locale = args[li + 1]
        let destination = URL(fileURLWithPath: args[ri + 1])
        precondition(locale == "en" || locale == "he")
        let application = NSApplication.shared
        _ = application.setActivationPolicy(.prohibited)
        let board = ClipboardEndpoint.inspect()
        var setupError: String?

        let localeIsCorrect = Locale.preferredLanguages.first?.hasPrefix(locale) == true
        if !localeIsCorrect || application.isActive || !application.windows.isEmpty {
            setupError = "Initial actual locale/no-window qualification failed"
        }

        if setupError == nil {
            equal("qualified.process-language", localeIsCorrect, true)
            equal("qualified.actual-original-locale-policy", LibraryPresentationPolicy.prefersHebrew(), locale == "he")
            equal("qualified.memory-endpoint-identity", ClipboardEndpoint.shared === board, true)
            equal("qualified.memory-endpoint-getter", board.getterCalls, 1)
            board.clearContents()
            equal("qualified.memory-endpoint-clear", board.string(forType: .string) == nil, true)
            equal("qualified.memory-endpoint-roundtrip", board.setString("qualified", forType: .string) && board.string(forType: .string) == "qualified", true)
            let cases = fixtures()
            for fixture in cases {
                equal("generic." + fixture.name, generic(fixture.item), locale == "he" ? fixture.hebrew : fixture.english)
                if let expected = fixture.canonicalConcrete {
                    equal("concrete-original." + fixture.name, fixture.item.formatForClipboard(), expected)
                }
            }
            equal("concrete-legacy-remains-arabic", make("0", "Book").formatForClipboard(),
                  "Book - ج: ٢ • ص: ١٢\nbody\n\n")
            equal("canonical-nil-concrete-remains-hebrew", make("Otzaria", "Book").formatForClipboard(),
                  "Book - כרך: 2 • עמ': 12\nbody\n\n")
            equal("unresolved-snippet-remains-unresolved", cases[7].item.hasResolvedSnippet, false)

            let canonical = cases[1].item
            let legacy = cases[8].item
            let arabic = cases[10].item
            let canonicalText = "Genesis - Genesis 1:3\nbody\n\n"
            let legacyText = locale == "he" ? "Book - כרך: 2 • עמ': 12\nbody\n\n" : "Book - vol. 2 • p. 12\nbody\n\n"
            let arabicText = "كتاب - ج: ٢ • ص: ١٢\nbody\n\n"
            let values = [canonical, legacy, arabic]
            array("array.sorted-indices", values, IndexSet([2, 0]), canonicalText + arabicText, board)
            array("array.duplicate-indices", values, IndexSet([0, 0, 1]), canonicalText + legacyText, board)
            array("array.out-of-range-skip", values, IndexSet([1, 99]), legacyText, board)
            array("array.empty-selection", values, IndexSet(), "", board)

            let biography = TarjamahResult(tarjamah: TarjamahMen(name: "entry", bk: 1, id: 1, bookTitle: "ספר", archive: 0),
                                          content: "biography", attributedText: NSAttributedString(string: "ביוגרפיה"))
            let arabicBiography = TarjamahResult(tarjamah: TarjamahMen(name: "entry", bk: 2, id: 1, bookTitle: "كتاب", archive: 0),
                                                content: "سيرة")
            equal("tarjamah.generic-hebrew", generic(biography), "ספר\nביוגרפיה\n\n")
            equal("tarjamah.generic-arabic", generic(arabicBiography), "كتاب\nسيرة\n\n")
            array("tarjamah.original-array", [biography, arabicBiography], IndexSet([0, 1]),
                  "ספר\nביוגרפיה\n\nكتاب\nسيرة\n\n", board)

            let table = SelectionTable(frame: .zero)
            route("route.selected-only", values, -1, IndexSet([1, 0]), canonicalText + legacyText, 1, 0, board, table)
            route("route.clicked-unselected", values, 0, IndexSet(integer: 1), canonicalText, 1, 0, board, table)
            route("route.clicked-selected", values, 0, IndexSet([0, 1]), canonicalText + legacyText, 1, 0, board, table)
            route("route.clicked-only", values, 2, IndexSet(), arabicText, 1, 0, board, table)
            route("route.clicked-out-of-range", values, 99, IndexSet(integer: 0), "", 1, 0, board, table)
            route("route.selected-out-of-range", values, -1, IndexSet([1, 99]), legacyText, 1, 0, board, table)
            route("route.no-selection", values, -1, IndexSet(), "untouched", 0, 1, board, table)
            equal("route.alert-values-present", ReusableFunc.alerts.first.map { !$0.0.isEmpty && !$0.1.isEmpty } ?? false, true)
            equal("qualified.no-window-after-routes", application.windows.isEmpty, true)
            equal("qualified.inactive-after-routes", application.isActive, false)
        }

        let receipt = Receipt(locale: locale, preferredLanguages: Locale.preferredLanguages,
                              bundleLanguages: Bundle.main.preferredLocalizations, endpoint: "declared process-local memory port",
                              checks: checks, setupError: setupError,
                              activationPolicy: application.activationPolicy().rawValue,
                              active: application.isActive, windowCount: application.windows.count)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(receipt).write(to: destination)
        let failures = checks.filter { !$0.passed }.count
        print("COPY_DISPATCH locale=\(locale) PASS=\(checks.count - failures) FAIL=\(failures) SETUP=\(setupError ?? "none")")
        if setupError != nil || failures > 0 { exit(1) }
    }
}
"""


def digest(data):
    return hashlib.sha256(data).hexdigest()


def run_recorded(command, output, label, timeout=120):
    result = subprocess.run(command, capture_output=True, text=True, timeout=timeout)
    (output / (label + ".stdout")).write_text(result.stdout)
    (output / (label + ".stderr")).write_text(result.stderr)
    return {"command": [str(x) for x in command], "returncode": result.returncode,
            "stdout_sha256": digest(result.stdout.encode()), "stderr_sha256": digest(result.stderr.encode())}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path, required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        raise SystemExit("The complete original clipboard source requires macOS/AppKit")
    args.repo = args.repo.resolve()
    args.output = args.output.absolute()
    args.swiftc = args.swiftc.absolute()
    args.output.mkdir(parents=True, exist_ok=False)
    started = time.time()
    source_hashes = {p: digest((args.repo / p).read_bytes()) for p in SOURCES}
    compiled_paths = []
    transformations = []
    for relative in SOURCES:
        original = (args.repo / relative).read_bytes()
        target = args.output / "original-source" / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(original)
        if relative == PRODUCT:
            lookup, replacement = ENDPOINT_LOOKUP.encode(), ENDPOINT_REPLACEMENT.encode()
            assert original.count(lookup) == 1 and replacement not in original
            transformed = original.replace(lookup, replacement)
            assert transformed.replace(replacement, lookup) == original
            assert original.split(b"#if os(macOS)", 1)[0] == transformed.split(b"#if os(macOS)", 1)[0]
            target = args.output / "compiled-source" / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(transformed)
            transformations.append({"path": relative, "original_sha256": digest(original),
                                    "compiled_sha256": digest(transformed), "from": ENDPOINT_LOOKUP,
                                    "to": ENDPOINT_REPLACEMENT, "occurrences": 1, "inverse_exact": True,
                                    "formatter_prefix_sha256": digest(original.split(b"#if os(macOS)", 1)[0])})
        compiled_paths.append(target)
    generated = {"CopyDispatchControls.swift": SWIFT}
    for filename, text in generated.items():
        (args.output / filename).write_text(text)
    runner = pathlib.Path(__file__).read_bytes()
    (args.output / "RUNNER.py").write_bytes(runner)
    inputs = {"sources": source_hashes, "runner_sha256": digest(runner),
              "generated": {k: digest(v.encode()) for k, v in generated.items()},
              "test_only_transformations": transformations}
    (args.output / "INPUTS.json").write_text(json.dumps(inputs, indent=2) + "\n")
    expected = {"per_locale_total": 75, "per_locale_product": 67, "per_locale_qualification": 8,
                "locales": ["en", "he"], "ordered_names": EXPECTED_ORDERED_NAMES}
    (args.output / "EXPECTED-CONTROLS.json").write_text(json.dumps(expected, indent=2) + "\n")
    sdk = subprocess.check_output(["xcrun", "--show-sdk-path"], text=True).strip()
    result = {"started_at": started, "platform": platform.platform(), "sdk": sdk,
              "swiftc": str(args.swiftc), "swiftc_sha256": digest(args.swiftc.read_bytes()),
              "input_manifest": inputs, "expected_controls": expected, "runs": []}
    result["swift_version"] = run_recorded([str(args.swiftc), "--version"], args.output, "swift-version", 20)
    result["xcode_version"] = run_recorded(["xcodebuild", "-version"], args.output, "xcode-version", 20)
    bundle = args.output / "CopyDispatchControls.app"
    executable = bundle / "Contents" / "MacOS" / "CopyDispatchControls"
    executable.parent.mkdir(parents=True)
    with (bundle / "Contents" / "Info.plist").open("wb") as stream:
        plistlib.dump({"CFBundleIdentifier": "org.otzaria.component.copy-dispatch",
                      "CFBundleExecutable": "CopyDispatchControls", "CFBundlePackageType": "APPL",
                      "CFBundleDevelopmentRegion": "en", "CFBundleLocalizations": ["en", "he"],
                      "LSBackgroundOnly": True}, stream)
    result["bundle_info_sha256"] = digest((bundle / "Contents" / "Info.plist").read_bytes())
    command = ["nice", "-n", "10", str(args.swiftc), "-j", "1", "-swift-version", "6",
               "-strict-concurrency=complete", "-parse-as-library", "-sdk", sdk,
               "-module-cache-path", str(args.output / "module-cache"),
               *map(str, compiled_paths), str(args.output / "CopyDispatchControls.swift"),
               "-framework", "AppKit", "-o", str(executable)]
    result["swift_compile"] = run_recorded(command, args.output, "swift-compile")
    if result["swift_compile"]["returncode"] == 0:
        result["executable_sha256"] = digest(executable.read_bytes())
        for locale in ["en", "he"]:
            case_file = args.output / (locale + ".CASES.json")
            command = [str(executable), "--locale", locale, "--receipt", str(case_file),
                       "-AppleLanguages", "(" + locale + ")", "-AppleLocale", "he_IL" if locale == "he" else "en_US"]
            run = run_recorded(command, args.output, locale + ".runtime", 30)
            run["locale"] = locale
            if case_file.exists():
                receipt = json.loads(case_file.read_text())
                run["case_sha256"] = digest(case_file.read_bytes())
                run["setup_error"] = receipt.get("setupError")
                run["ordered_names_match"] = [c["name"] for c in receipt["checks"]] == EXPECTED_ORDERED_NAMES
                run["passed"] = sum(c["passed"] for c in receipt["checks"])
                run["failed"] = sum(not c["passed"] for c in receipt["checks"])
                run["count"] = len(receipt["checks"])
                for group, qualification in [("qualification", True), ("product", False)]:
                    rows = [c for c in receipt["checks"] if c["name"].startswith("qualified.") == qualification]
                    run[group] = {"passed": sum(c["passed"] for c in rows), "failed": sum(not c["passed"] for c in rows), "count": len(rows)}
            else:
                run.update(setup_error="Missing runtime receipt", passed=0, failed=0, count=0, ordered_names_match=False)
            result["runs"].append(run)
    result["source_after"] = {p: digest((args.repo / p).read_bytes()) for p in SOURCES}
    result["inputs_unchanged"] = result["source_after"] == source_hashes and digest(pathlib.Path(__file__).read_bytes()) == inputs["runner_sha256"]
    result["passed"] = sum(r["passed"] for r in result["runs"])
    result["failed"] = sum(r["failed"] for r in result["runs"])
    result["finished_at"] = time.time()
    result["scope"] = "Original seven-source formatter/generic array/copyResults control-flow component. Only the ancillary general-clipboard expression is reversibly replaced with a memory endpoint. Actual original locale policy; declared table-selection and alert ports. Native clipboard/IPC, UI/HID, app/engine/provider/database/codec acceptance NOT_RUN."
    (args.output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({k: result[k] for k in ["passed", "failed", "inputs_unchanged", "finished_at"]}))
    success = (result.get("swift_compile", {}).get("returncode") == 0 and
               all(result[k]["returncode"] == 0 for k in ["swift_version", "xcode_version"]) and
               len(result["runs"]) == 2 and all(r["returncode"] == 0 and r["ordered_names_match"] and r["count"] == 75 and not r["setup_error"] and r["failed"] == 0 for r in result["runs"]) and
               result["inputs_unchanged"])
    return 0 if success else 1


if __name__ == "__main__":
    sys.exit(main())
