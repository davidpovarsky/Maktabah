#!/usr/bin/env python3
"""Portable regressions for embedded Zayit paging and authorization of result taps."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

SESSION = "Source/ZayitSearch/ZayitSearchSessionController.swift"
UNIFIED = "Source/ZayitSearch/UnifiedSearchSessionController.swift"
VIEW_MODEL = "Vendor/ZayitSearchPort/Swift/ZayitSearchViewModel.swift"
SEARCH_MODE = "Source/Features/Search/iOS/SearchModeView.swift"
RESULTS_LIST = "Source/Features/Search/iOS/SearchResultsListView.swift"
CONTINUATION = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSearchContinuation.swift"
FIXTURE = Path(__file__).with_name("ZayitResultSourceFixtures.swift")
INPUTS = (
    SESSION, UNIFIED, VIEW_MODEL,
    "Vendor/ZayitSearchPort/Swift/ZayitSearchModels.swift",
    "Source/ChavrusaText/SearchContinuation/OriginalSearchPageLedger.swift",
    "Tests/HQ/search/CombineFixture.swift",
    SEARCH_MODE, RESULTS_LIST, CONTINUATION,
)
SWIFT_INPUTS = INPUTS[2:6]


def exact(source, start, end="\n    }"):
    if source.count(start) != 1:
        raise ValueError("Missing or ambiguous declaration: " + start)
    first = source.index(start)
    last = source.index(end, first)
    return source[first:last + (len(end) if end == "\n    }" else 0)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    raw = {name: (args.root / name).read_bytes() for name in INPUTS}
    production = {name: data.decode("utf-8") for name, data in raw.items()}
    session, unified = production[SESSION], production[UNIFIED]
    result_source = "    struct ResultSource:"
    witness = ""
    retained = ""
    if result_source in session:
        witness = exact(session, result_source) + "\n" + exact(session, "    func currentResultSource(")
        retained = exact(unified, "    private var zayitResultSource:", "\n")
    owner = "\n".join(exact(unified, marker) for marker in (
        "    private func runZayitSearch(", "    func loadNextPage()",
        "    private func cacheZayitHits(", "    private func zayitHitID(",
    ))
    source_check = "    private var hasCurrentZayitResultSource:"
    if source_check in unified:
        owner += "\n" + exact(unified, source_check)
    owner += "\n" + exact(unified, "    func openResult(", "\n        let textVersionIntent") + "\n    }"
    results_list = production[RESULTS_LIST]
    projection = exact(results_list, "struct SearchResultGroup:", "\nstruct SearchResultsListView:")
    projection += "\n@MainActor struct OriginalListProjection {\n    let results: [SearchResultItem]\n"
    projection += exact(results_list, "    private var groupedResults:")
    canonical_key = "    private func canonicalKey("
    if canonical_key in results_list:
        projection += "\n" + exact(results_list, canonical_key)
    projection += "\n    var groups: [SearchResultGroup] { groupedResults }\n}"
    projection += "\nenum MaktabahSearchContinuationIdentity {\n"
    projection += exact(production[CONTINUATION], "    static func group(") + "\n}"
    fixture = FIXTURE.read_text(encoding="utf-8")
    source = (fixture.replace("__PRODUCTION_RESULT_SOURCE__", witness)
                .replace("__PRODUCTION_RETAINED_SOURCE__", retained)
                .replace("__PRODUCTION_GROUPING__", projection)
                .replace("__PRODUCTION_UNIFIED_METHODS__", owner))
    (out / "Controls.swift").write_text(source, encoding="utf-8")
    files = [out / "Controls.swift"]
    for name in SWIFT_INPUTS:
        target = out / Path(name).name
        text = production[name].removeprefix("import Combine\n") if name == VIEW_MODEL else production[name]
        target.write_text(text, encoding="utf-8")
        files.append(target)
    wiring = {
        "mapped_hit_id": "backendHitID: zayitHitID(hit)" in unified,
        "original_ui_tap_generation_guard": (
            "guard session.nativeContinuationGeneration == publishedGeneration else { return }\n"
            "            session.openResult(item, using: navigationManager)"
            in production[SEARCH_MODE]
        ),
    }
    assert all(wiring.values()), "Original source mapping or tap wiring changed"
    executable = out / ("controls.exe" if os.name == "nt" else "controls")
    command = ["swiftc", "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
               "-parse-as-library", *map(str, files), "-o", str(executable)]
    compiled = subprocess.run(command, capture_output=True, text=True, encoding="utf-8", timeout=120)
    (out / "compile.log").write_text(compiled.stdout + compiled.stderr, encoding="utf-8")
    summary = {
        "scope": "Original page owner and verbatim embedded Zayit submission, paging, hit mapping key and tap branch",
        "boundaries": "Controlled SwiftUI/Combine delivery, configured source metadata, provider and native reader navigation",
        "sources": {name: hashlib.sha256(data).hexdigest() for name, data in raw.items()},
        "generated": {f.name: hashlib.sha256(f.read_bytes()).hexdigest() for f in files},
        "wiring": wiring, "compile_exit": compiled.returncode,
    }
    code = compiled.returncode
    if code:
        print(compiled.stdout + compiled.stderr, end="")
    else:
        run = subprocess.run([str(executable)], capture_output=True, text=True, encoding="utf-8", timeout=30)
        (out / "run.log").write_text(run.stdout + run.stderr, encoding="utf-8")
        print(run.stdout + run.stderr, end="")
        summary.update(run_exit=run.returncode,
                       passed=sum(line.startswith("PASS ") for line in run.stdout.splitlines()),
                       failed=sum(line.startswith("FAIL ") for line in run.stdout.splitlines()))
        code = run.returncode
    (out / "RESULT.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    return code


if __name__ == "__main__":
    raise SystemExit(main())
