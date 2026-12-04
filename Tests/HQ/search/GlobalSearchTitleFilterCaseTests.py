#!/usr/bin/env python3
"""Check the original loaded-title getter with unchanged original normalization.

The three declarations are copied verbatim from their original source files.
The session and result row are explicit in-memory value boundaries: no controller,
provider, database, UI event loop or user history is created or executed.
"""
import argparse
import hashlib
import json
import pathlib
import re
import subprocess
import sys
import time

PRESENTATION = pathlib.Path("Source/ChavrusaText/Search/UI/GlobalSearchSessionPresentation.swift")
NORMALIZER = pathlib.Path("Source/Core/TextProcessing/String+Arabic.swift")

HARNESS = r'''
import Foundation

/// The getter reads only bookTitle. Fixture identity/payload make loss,
/// reordering or replacement of returned original rows observable.
private struct SearchResultItem: Equatable {
    let fixtureID: Int
    let bookTitle: String
    let payload: String
}

@MainActor private final class UnifiedSearchSessionController {
    var results: [SearchResultItem]
    var resultKitabFilter: String
    init(results: [SearchResultItem], filter: String = "") {
        self.results = results
        self.resultKitabFilter = filter
    }
}

extension String {
__NORMALIZER__
}
extension UnicodeScalar {
__HARAKAT__
}
extension UnifiedSearchSessionController {
__GETTER__
}

@main private enum LoadedTitleFilterChecks {
    @MainActor static func main() {
        var passed = 0
        var failed = 0
        func check(_ condition: Bool, _ name: String) {
            if condition { passed += 1; print("PASS " + name) }
            else { failed += 1; print("FAIL " + name) }
        }
        let titles = [
            "Genesis", "genesis", "GENESIS", "Exodus",
            "Café", "Cafe", "Cafe\u{0301}",
            "בראשית", "בְּרֵאשִׁית",
            "كتاب", "كِتاب", "كـتاب",
            "משנה Torah", "Book [A]", "Genesis", "Ｇｅｎｅｓｉｓ",
            "Étude", "Ωδή", ""
        ]
        let original = titles.enumerated().map {
            SearchResultItem(fixtureID: $0.offset, bookTitle: $0.element, payload: "retained:\($0.offset)")
        }
        let all = Array(original.indices)
        let genesis = [0, 1, 2, 14, 15]
        // Expected IDs are independent literals, never calculated with the
        // production comparison/normalization under test.
        let cases: [(String, String, [Int])] = [
            ("empty", "", all),
            ("whitespace-only", " \n\t ", all),
            ("mixed-case", "Genesis", genesis),
            ("lowercase", "genesis", genesis),
            ("uppercase", "GENESIS", genesis),
            ("alternating-case", "GeNeSiS", genesis),
            ("trimmed-case", "  genesis\n", genesis),
            ("substring-case", "nes", genesis),
            ("unchanged-title", "Exodus", [3]),
            ("second-lowercase", "exodus", [3]),
            ("diacritic-sensitive-plain", "Cafe", [5]),
            ("diacritic-sensitive-plain-case", "cafe", [5]),
            ("diacritic-sensitive-accent", "Café", [4, 6]),
            ("diacritic-sensitive-accent-case", "café", [4, 6]),
            ("accented-substring", "fé", [4, 6]),
            ("plain-substring", "fe", [5]),
            ("hebrew", "בראשית", [7]),
            ("hebrew-substring", "ראש", [7]),
            ("pointed-hebrew", "  בְּרֵאשִׁית ", [8]),
            ("arabic", "كتاب", [9, 11]),
            ("tatweel-query", "كـتاب", [9, 11]),
            ("pointed-arabic", "كِتاب", [10]),
            ("mixed-script-lowercase", "torah", [12]),
            ("mixed-script-uppercase", "TORAH", [12]),
            ("mixed-script-hebrew", "משנה", [12]),
            ("literal-bracket-case", "[a]", [13]),
            ("literal-bracket-unchanged", "[A]", [13]),
            ("not-regex", "Book.*", []),
            ("no-match", "no such book", []),
            ("normalized-empty", "ـ", all),
            ("accented-uppercase-first", "Étude", [16]),
            ("accented-lowercase-first", "étude", [16]),
            ("accent-is-not-case", "Etude", []),
            ("greek-case", "ωδή", [17]),
            ("greek-accent-preserved", "Ωδη", []),
            ("not-multiword-fuzzy", "genesis exodus", [])
        ]
        let session = UnifiedSearchSessionController(results: original)
        for (name, query, ids) in cases {
            session.resultKitabFilter = query
            let selected = session.filteredResults
            let expected = ids.map { original[$0] }
            check(selected == expected, name + "/exact-original-rows-and-order")
            check(session.results == original && session.resultKitabFilter == query,
                  name + "/input-values-preserved")
        }
        session.results = []
        for (index, query) in ["", "Genesis", "בראשית", "  "].enumerated() {
            session.resultKitabFilter = query
            check(session.filteredResults.isEmpty, "empty-results-\(index)/empty")
            check(session.results.isEmpty && session.resultKitabFilter == query,
                  "empty-results-\(index)/input-values-preserved")
        }
        print("SUMMARY pass=\(passed) fail=\(failed)")
        exit(failed == 0 ? 0 : 1)
    }
}
'''

def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def declaration(source, signature):
    pattern = r"(?ms)^    " + re.escape(signature) + r" \{.*?^    \}"
    matches = list(re.finditer(pattern, source))
    if len(matches) != 1:
        raise ValueError("Expected exactly one original declaration: " + signature)
    match = matches[0]
    return match.group(), source[:match.start()].count("\n") + 1

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--checkout", required=True, type=pathlib.Path)
    parser.add_argument("--presentation-source", type=pathlib.Path)
    parser.add_argument("--output", required=True, type=pathlib.Path)
    parser.add_argument("--module-cache", required=True, type=pathlib.Path)
    parser.add_argument("--swiftc", required=True, type=pathlib.Path)
    args = parser.parse_args()
    root = args.checkout.resolve()
    presentation = (args.presentation_source or root / PRESENTATION).resolve()
    normalizer = root / NORMALIZER
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    args.module_cache.mkdir(parents=True, exist_ok=True)
    started = time.time()
    result = {
        "scope": "original loaded-title getter and normalization component",
        "boundaries": ["in-memory session values", "result-row identity/title/payload values"],
        "presentationSHA256": sha256(presentation),
        "normalizerSHA256": sha256(normalizer),
        "startedAtUnix": started,
        "controllersEnginesStoresOrUIExecuted": False,
    }
    rc = 2
    try:
        getter, getter_line = declaration(presentation.read_text(), "var filteredResults: [SearchResultItem]")
        normalizer_source = normalizer.read_text()
        normalize, normalize_line = declaration(normalizer_source, "func normalizeArabic(_ removeDiacritics: Bool = true) -> String")
        harakat, harakat_line = declaration(normalizer_source, "var isArabicHarakat: Bool")
        result["originalDeclarations"] = [
            {"role": role, "line": line, "sha256": hashlib.sha256(text.encode()).hexdigest(), "text": text}
            for role, line, text in [
                ("filteredResults", getter_line, getter),
                ("normalizeArabic", normalize_line, normalize),
                ("isArabicHarakat", harakat_line, harakat),
            ]
        ]
        source = (HARNESS.replace("__GETTER__", getter)
                         .replace("__NORMALIZER__", normalize)
                         .replace("__HARAKAT__", harakat))
        probe = output / "LoadedTitleFilterProbe.swift"
        probe.write_text(source, encoding="utf-8")
        inputs = [
            {"path": str(path), "sha256": sha256(path)}
            for path in [presentation, normalizer, probe, pathlib.Path(__file__).resolve()]
        ]
        (output / "INPUTS.json").write_text(json.dumps(inputs, indent=2) + "\n")
        version = subprocess.run([str(args.swiftc), "--version"], capture_output=True, text=True, timeout=10)
        (output / "swift-version.txt").write_text(version.stdout + version.stderr)
        result["swiftVersionRC"] = version.returncode
        binary = output / "loaded-title-filter-checks"
        command = [
            "/usr/bin/nice", "-n", "10", str(args.swiftc),
            "-parse-as-library", "-swift-version", "6", "-strict-concurrency=complete",
            "-warnings-as-errors", "-module-cache-path", str(args.module_cache.resolve()),
            str(probe), "-o", str(binary),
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
