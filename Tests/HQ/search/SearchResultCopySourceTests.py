#!/usr/bin/env python3
"""Verify the original search-result Copy with source value preparation.

Four complete original model/helper files and the original CopyableResult
protocol declaration are compiled unchanged. The original menu closure body is
copied verbatim; on macOS its existing canImport(UIKit) branch is excluded.
The probe returns the prepared value for observation. No UIKit pasteboard,
UI event loop, resolver, codec, engine or user-data operation is executed.
"""
import argparse
import hashlib
import json
import pathlib
import re
import subprocess
import sys
import time

VIEW = pathlib.Path("Source/Features/Search/iOS/SearchResultsListView.swift")
PROTOCOL = pathlib.Path("Source/Features/Search/Models/CopyableResult.swift")
ORIGINALS = [
    pathlib.Path("Source/Features/Search/Models/SearchResultItem.swift"),
    pathlib.Path("Source/LibraryBackend/LibraryBackendModels.swift"),
    pathlib.Path("Source/Extensions/NSAttributedString+Archiving.swift"),
    pathlib.Path("Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift"),
]

HARNESS = r'''
import Foundation

__PROTOCOL__

// Value observation boundary: the original UIKit guard stays unchanged.
// Returning the prepared value does not invoke a pasteboard or SwiftUI.
@MainActor private func originalCopyWithSourceValue(_ item: SearchResultItem) -> String {
__COPY_BODY__
    return combined
}

// The existing plain Copy assignment's exact right-hand expression.
private func originalPlainCopyValue(_ item: SearchResultItem) -> String {
    return __PLAIN_VALUE__
}

private struct Fixture {
    let name: String
    let item: SearchResultItem
    let body: String
    let expected: String
    let requiredReference: String?
}

@main private enum SearchCopySourceChecks {
    @MainActor static func main() {
        var passed = 0
        var failed = 0
        func check(_ condition: Bool, _ name: String, actual: String? = nil) {
            if condition {
                passed += 1
                print("PASS " + name)
            } else {
                failed += 1
                print("FAIL " + name)
                if let actual { print("  actual=" + String(reflecting: actual)) }
            }
        }
        let genesis = TextLocator(backend: .otzaria, workKey: "Genesis", position: .canonicalRef("Genesis 1:1"))
        let sefariaGenesis = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1:1"))
        let berakhot = TextLocator(backend: .otzaria, workKey: "Berakhot", position: .legacyLine(18))

        func item(archive: String, title: String, page: Int, part: Int,
                  body: String?, locator: TextLocator? = nil, reference: String? = nil) -> SearchResultItem {
            SearchResultItem(
                archive: archive, tableName: "fixture", bookId: 37, bookTitle: title,
                page: page, part: part, attributedText: body.map { NSAttributedString(string: $0) },
                backendLocator: locator, locationDisplayText: reference
            )
        }

        // Expected strings are independent literals, not calculated with the
        // formatter or the menu preparation under test.
        let fixtures: [Fixture] = [
            .init(name: "canonical-hebrew-over-numeric-location",
                  item: item(archive: "Otzaria", title: "בראשית", page: 99, part: 7,
                             body: "בראשית ברא אלהים", locator: genesis, reference: "בראשית א, א"),
                  body: "בראשית ברא אלהים",
                  expected: "בראשית - בראשית א, א\nבראשית ברא אלהים\n\n",
                  requiredReference: "בראשית א, א"),
            .init(name: "canonical-sefaria-english",
                  item: item(archive: "Sefaria", title: "Genesis", page: 0, part: 0,
                             body: "In the beginning…", locator: sefariaGenesis, reference: "Genesis 1:1"),
                  body: "In the beginning…",
                  expected: "Genesis - Genesis 1:1\nIn the beginning…\n\n",
                  requiredReference: "Genesis 1:1"),
            .init(name: "zayit-original-locator-reference",
                  item: item(archive: "Zayit", title: "ברכות", page: 0, part: 0,
                             body: "מאימתי קורין", locator: berakhot, reference: "בבלי ברכות ב א"),
                  body: "מאימתי קורין",
                  expected: "ברכות - בבלי ברכות ב א\nמאימתי קורין\n\n",
                  requiredReference: "בבלי ברכות ב א"),
            .init(name: "hebrew-volume-and-page",
                  item: item(archive: "Otzaria", title: "משנה", page: 42, part: 3, body: "משנה א"),
                  body: "משנה א",
                  expected: "משנה - כרך: 3 • עמ': 42\nמשנה א\n\n",
                  requiredReference: "כרך: 3 • עמ': 42"),
            .init(name: "hebrew-volume-only",
                  item: item(archive: "Otzaria", title: "תלמוד", page: 0, part: 6, body: "גמרא"),
                  body: "גמרא",
                  expected: "תלמוד - כרך: 6\nגמרא\n\n",
                  requiredReference: "כרך: 6"),
            .init(name: "hebrew-page-only",
                  item: item(archive: "Sefaria", title: "מדרש", page: 23, part: 0, body: "מדרש א"),
                  body: "מדרש א",
                  expected: "מדרש - עמ': 23\nמדרש א\n\n",
                  requiredReference: "עמ': 23"),
            .init(name: "original-legacy-arabic-digits",
                  item: item(archive: "1", title: "كتاب الإيمان", page: 31, part: 2, body: "باب الإيمان"),
                  body: "باب الإيمان",
                  expected: "كتاب الإيمان - ج: ٢ • ص: ٣١\nباب الإيمان\n\n",
                  requiredReference: "ج: ٢ • ص: ٣١"),
            .init(name: "unknown-legacy-location",
                  item: item(archive: "1", title: "كتاب", page: -1, part: -1, body: "نص"),
                  body: "نص",
                  expected: "كتاب\nنص\n\n",
                  requiredReference: nil),
            .init(name: "unknown-hebrew-location-unmodified-unicode",
                  item: item(archive: "Otzaria", title: "טקסט", page: 0, part: 0,
                             body: "אָב 👩‍👧\nسطر & <tag>"),
                  body: "אָב 👩‍👧\nسطر & <tag>",
                  expected: "טקסט\nאָב 👩‍👧\nسطر & <tag>\n\n",
                  requiredReference: nil),
            .init(name: "resolved-empty-body-retains-reference",
                  item: item(archive: "Otzaria", title: "בראשית", page: 0, part: 0,
                             body: "", locator: genesis, reference: "בראשית א, א"),
                  body: "",
                  expected: "בראשית - בראשית א, א\n\n\n",
                  requiredReference: "בראשית א, א"),
            .init(name: "unresolved-body-does-not-invoke-resolver",
                  item: item(archive: "Sefaria", title: "Genesis", page: 0, part: 0,
                             body: nil, locator: sefariaGenesis, reference: "Genesis 1:1"),
                  body: "",
                  expected: "Genesis - Genesis 1:1\n\n\n",
                  requiredReference: "Genesis 1:1"),
            .init(name: "empty-display-reference-uses-original-numeric-fallback",
                  item: item(archive: "Otzaria", title: "מפרש", page: 9, part: 4,
                             body: "ביאור", reference: ""),
                  body: "ביאור",
                  expected: "מפרש - כרך: 4 • עמ': 9\nביאור\n\n",
                  requiredReference: "כרך: 4 • עמ': 9"),
        ]
        for fixture in fixtures {
            let copied = originalCopyWithSourceValue(fixture.item)
            check(fixture.item.formatForClipboard() == fixture.expected,
                  fixture.name + ".original-formatter-control")
            check(copied == fixture.expected, fixture.name + ".menu-prepared-value", actual: copied)
            check(originalPlainCopyValue(fixture.item) == fixture.body,
                  fixture.name + ".plain-copy-value-preserved")
            if let reference = fixture.requiredReference {
                check(copied.contains(reference), fixture.name + ".source-reference-retained", actual: copied)
            }
        }
        print("SUMMARY pass=\(passed) fail=\(failed)")
        exit(failed == 0 ? 0 : 1)
    }
}
'''

def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def menu_body(source, label):
    pattern = (r'(?ms)^                    Button\(String\(localized: "' + re.escape(label)
               + r'", defaultValue: "[^"]*"\), systemImage: "[^"]*"\) \{\n'
               + r'(.*?)^                    \}')
    matches = list(re.finditer(pattern, source))
    if len(matches) != 1:
        raise ValueError("Expected one original menu action: " + label)
    match = matches[0]
    return match.group(1), source[:match.start(1)].count("\n") + 1

def protocol_declaration(source):
    matches = list(re.finditer(r"(?ms)^protocol CopyableResult \{.*?^\}", source))
    if len(matches) != 1:
        raise ValueError("Expected one original CopyableResult protocol")
    match = matches[0]
    return match.group(), source[:match.start()].count("\n") + 1

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=pathlib.Path, required=True)
    parser.add_argument("--out", type=pathlib.Path, required=True)
    parser.add_argument("--module-cache", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path, required=True)
    args = parser.parse_args()
    output = args.out.resolve()
    output.mkdir(parents=True, exist_ok=False)
    args.module_cache.mkdir(parents=True, exist_ok=True)
    started = time.time()
    rc = 2
    result = {
        "scope": "original Copy with source value preparation and original concrete formatter",
        "boundary": "macOS excludes unchanged UIKit pasteboard guard; appended return observes prepared value",
        "noExecution": ["UIKit pasteboard", "SwiftUI", "codec", "resolver", "engine", "user data"],
        "fullOriginalFiles": [str(p) for p in ORIGINALS],
    }
    try:
        if sys.platform != "darwin":
            raise RuntimeError("This focused regression requires macOS for the original AppKit archiving declarations")
        root = args.root.resolve()
        view = root / VIEW
        protocol = root / PROTOCOL
        originals = [root / path for path in ORIGINALS]
        with_source, source_line = menu_body(view.read_text(encoding="utf-8"), "Copy with source")
        plain, plain_line = menu_body(view.read_text(encoding="utf-8"), "Copy")
        expected_guard = "#if canImport(UIKit)"
        if with_source.count(expected_guard) != 1 or with_source.count("UIPasteboard.general.string = combined") != 1:
            raise ValueError("Original Copy with source platform/assignment boundary changed")
        expression_matches = re.findall(r"(?m)^\s*UIPasteboard\.general\.string = ([^\n]+)$", plain)
        if len(expression_matches) != 1:
            raise ValueError("Expected one original plain Copy value expression")
        expression = expression_matches[0]
        declaration, protocol_line = protocol_declaration(protocol.read_text(encoding="utf-8"))
        result["originalDeclarations"] = [
            {"role": role, "line": line, "sha256": hashlib.sha256(text.encode()).hexdigest(), "text": text}
            for role, line, text in [
                ("copyWithSourceBody", source_line, with_source),
                ("plainCopyValueExpression", plain_line, expression),
                ("CopyableResultProtocol", protocol_line, declaration),
            ]
        ]
        source = (HARNESS.replace("__COPY_BODY__", with_source)
                         .replace("__PLAIN_VALUE__", expression)
                         .replace("__PROTOCOL__", declaration))
        probe = output / "SearchResultCopySourceProbe.swift"
        probe.write_text(source, encoding="utf-8")
        inputs = [
            {"path": str(path), "sha256": sha256(path)}
            for path in [view, protocol, *originals, probe, pathlib.Path(__file__).resolve()]
        ]
        (output / "INPUTS.json").write_text(json.dumps(inputs, indent=2) + "\n")
        version = subprocess.run([str(args.swiftc), "--version"], capture_output=True, text=True, timeout=10)
        (output / "swift-version.txt").write_text(version.stdout + version.stderr)
        result["swiftVersionRC"] = version.returncode
        binary = output / "search-copy-source-checks"
        command = [
            "/usr/bin/nice", "-n", "10", str(args.swiftc), "-j1",
            "-parse-as-library", "-swift-version", "6", "-strict-concurrency=complete",
            "-warnings-as-errors", "-module-cache-path", str(args.module_cache.resolve()),
            *map(str, originals), str(probe), "-o", str(binary),
        ]
        (output / "COMMAND.json").write_text(json.dumps(command, indent=2) + "\n")
        compiled = subprocess.run(command, capture_output=True, text=True, timeout=90)
        (output / "compile.stdout").write_text(compiled.stdout)
        (output / "compile.stderr").write_text(compiled.stderr)
        result["compileRC"] = compiled.returncode
        if compiled.returncode == 0:
            ran = subprocess.run([str(binary)], capture_output=True, text=True, timeout=20)
            (output / "run.stdout").write_text(ran.stdout)
            (output / "run.stderr").write_text(ran.stderr)
            result["runRC"] = ran.returncode
            summaries = re.findall(r"^SUMMARY pass=(\d+) fail=(\d+)$", ran.stdout, re.M)
            if len(summaries) != 1:
                raise ValueError("Expected one actual runtime summary")
            result["passed"], result["failed"] = map(int, summaries[0])
            result["inputHashesUnchanged"] = all(sha256(pathlib.Path(row["path"])) == row["sha256"] for row in inputs)
            rc = ran.returncode if result["inputHashesUnchanged"] else 2
        else:
            rc = compiled.returncode
    except Exception as error:
        result["exception"] = str(error)
    finally:
        result["durationSeconds"] = round(time.time() - started, 6)
        result["harnessRC"] = rc
        (output / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
        print(json.dumps({k: v for k, v in result.items() if k != "originalDeclarations"}, ensure_ascii=False))
    return rc

if __name__ == "__main__":
    sys.exit(main())
