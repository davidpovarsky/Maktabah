#!/usr/bin/env python3
"""Regression for the original mapper's exact UTF16 no-provider contract.

Compile the complete original production file, with no extraction or model
doubles. Explicit mapping controls use its existing closure provider. Current
production callers supply mappings or identical text; this is a helper contract
reproduction, not an observed UI failure or native renderer acceptance.
"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys

SOURCE = "Source/ChavrusaText/ReaderRendering/ReaderSelectionRangeMapper.swift"
SWIFT = r'''
import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

private struct Checks {
    var passed = 0
    var failed = 0
    var observations: [[String: Any]] = []
    let mapper = ReaderSelectionRangeMapper()

    mutating func check(_ condition: Bool, _ message: String) {
        if condition { passed += 1; print("PASS \(message)") }
        else { failed += 1; print("FAIL \(message)") }
    }

    func requiresMapping(_ result: Result<MappedSelection, SelectionMappingError>) -> Bool {
        if case .failure(.mappingRequiredAcrossDifferentRenders) = result { return true }
        return false
    }

    func matches(_ result: Result<MappedSelection, SelectionMappingError>,
                 source: String, range: NSRange, text: String, segment: String? = nil) -> Bool {
        guard case .success(let value) = result else { return false }
        return value.sourceRange == range && value.selectedText.utf16.elementsEqual(text.utf16)
            && value.fullSourceText.utf16.elementsEqual(source.utf16) && value.segmentIdentifier == segment
    }

    func description(_ result: Result<MappedSelection, SelectionMappingError>) -> [String: Any] {
        switch result {
        case .success(let value):
            ["kind": "success", "selectedText": value.selectedText,
             "sourceRange": [value.sourceRange.location, value.sourceRange.length]]
        case .failure(let error): ["kind": "failure", "error": String(describing: error)]
        }
    }

    mutating func run() {
        let cases: [(name: String, source: String, display: String, sameOffsets: Bool)] = [
            ("Hebrew presentation form", "\u{05E9}\u{05C1} X", "\u{FB2A} X", false),
            ("Latin canonical composition", "e\u{0301} X", "\u{00E9} X", false),
            ("Hangul canonical composition", "\u{1100}\u{1161} X", "\u{AC00} X", false),
            ("Hebrew combining-mark order", "\u{05D0}\u{05B8}\u{05B7} X", "\u{05D0}\u{05B7}\u{05B8} X", true)
        ]
        for item in cases {
            let displayedRange = (item.display as NSString).range(of: "X")
            let sourceRange = (item.source as NSString).range(of: "X")
            check(item.source == item.display && !item.source.utf16.elementsEqual(item.display.utf16),
                  "\(item.name): canonical equality does not establish exact UTF16 identity")
            check((displayedRange == sourceRange) == item.sameOffsets,
                  "\(item.name): measured original display/source coordinates")
            let unmapped = mapper.mapSelection(displayedRange: displayedRange, sourceText: item.source,
                                               displayedText: item.display, segmentIdentifier: "segment")
            observations.append(["name": item.name, "sourceUTF16": Array(item.source.utf16),
                                 "displayUTF16": Array(item.display.utf16),
                                 "displayedRange": [displayedRange.location, displayedRange.length],
                                 "expectedSourceRange": [sourceRange.location, sourceRange.length],
                                 "unmapped": description(unmapped)])
            check(requiresMapping(unmapped), "\(item.name): distinct renders require explicit mapping")

            var observed: [NSRange] = []
            let provider = ClosureRangeMappingProvider { incoming in observed.append(incoming); return sourceRange }
            let explicit = mapper.mapSelection(displayedRange: displayedRange, sourceText: item.source,
                                               displayedText: item.display, segmentIdentifier: "segment",
                                               mappingProvider: provider)
            check(matches(explicit, source: item.source, range: sourceRange, text: "X", segment: "segment"),
                  "\(item.name): original explicit mapping preserves source selection/provenance")
            check(observed == [displayedRange], "\(item.name): original provider receives displayed range exactly once")
            let identical = mapper.mapSelection(displayedRange: sourceRange, sourceText: item.source,
                                                displayedText: item.source)
            check(matches(identical, source: item.source, range: sourceRange, text: "X"),
                  "\(item.name): identical source/display needs no provider")
        }

        check(requiresMapping(mapper.mapSelection(displayedRange: NSRange(location: 2, length: 1),
                    sourceText: "A X", displayedText: "B X")), "ordinary distinct text still requires mapping")
        check(matches(mapper.mapSelection(displayedRange: NSRange(location: 3, length: 1),
                    sourceText: "e\u{0301} X"), source: "e\u{0301} X", range: NSRange(location: 3, length: 1), text: "X"),
              "absent display text retains original source-coordinate contract")

        let displayed = NSRange(location: 2, length: 1)
        let nilProvider = mapper.mapSelection(displayedRange: displayed, sourceText: "e\u{0301} X",
                    displayedText: "\u{00E9} X", mappingProvider: ClosureRangeMappingProvider { _ in nil })
        if case .failure(.mappingProviderFailed(displayed)) = nilProvider {
            check(true, "explicit failed mapping preserves original error")
        } else { check(false, "explicit failed mapping preserves original error") }

        let invalidProvider = mapper.mapSelection(displayedRange: displayed, sourceText: "e\u{0301} X",
                    displayedText: "\u{00E9} X", mappingProvider: ClosureRangeMappingProvider { _ in NSRange(location: Int.max, length: 1) })
        if case .failure(.mappingProviderFailed(displayed)) = invalidProvider {
            check(true, "explicit overflowed mapping remains rejected")
        } else { check(false, "explicit overflowed mapping remains rejected") }

        if case .failure(.emptySelection) = mapper.mapSelection(displayedRange: NSRange(location: 0, length: 0), sourceText: "X") {
            check(true, "empty selection still rejected")
        } else { check(false, "empty selection still rejected") }
        if case .failure(.negativeLocation(-1)) = mapper.mapSelection(displayedRange: NSRange(location: -1, length: 1), sourceText: "X") {
            check(true, "negative display coordinate still rejected")
        } else { check(false, "negative display coordinate still rejected") }
        if case .failure(.integerOverflow) = mapper.mapSelection(displayedRange: NSRange(location: Int.max - 2, length: 10), sourceText: "X") {
            check(true, "display range arithmetic remains checked")
        } else { check(false, "display range arithmetic remains checked") }
        if case .failure(.outOfBounds(_, _, _, "displayedText")) = mapper.mapSelection(
            displayedRange: NSRange(location: 3, length: 1), sourceText: "e\u{0301} X", displayedText: "\u{00E9} X") {
            check(true, "display bounds are checked before identity admission")
        } else { check(false, "display bounds are checked before identity admission") }

        let emoji = "A😀B"
        if case .failure(.invalidUnicodeBoundary) = mapper.mapSelection(
            displayedRange: NSRange(location: 2, length: 1), sourceText: emoji, displayedText: emoji) {
            check(true, "identity selection cannot split a surrogate pair")
        } else { check(false, "identity selection cannot split a surrogate pair") }
        if case .failure(.invalidUnicodeBoundary) = mapper.mapSelection(
            displayedRange: NSRange(location: 0, length: 1), sourceText: emoji, displayedText: "Q",
            mappingProvider: ClosureRangeMappingProvider { _ in NSRange(location: 2, length: 1) }) {
            check(true, "explicit mapping cannot split a source surrogate pair")
        } else { check(false, "explicit mapping cannot split a source surrogate pair") }
        check(matches(mapper.mapSelection(displayedRange: NSRange(location: 1, length: 2),
                    sourceText: emoji, displayedText: emoji), source: emoji, range: NSRange(location: 1, length: 2), text: "😀"),
              "whole surrogate-pair selection remains available")
    }
}

@main
private enum Main {
    static func main() throws {
        var checks = Checks(); checks.run()
        try JSONSerialization.data(withJSONObject: checks.observations, options: [.prettyPrinted, .sortedKeys])
            .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("RESULT {\"passed\":\(checks.passed),\"failed\":\(checks.failed)}")
        if checks.failed > 0 { exit(1) }
    }
}
'''


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--swiftc", required=True)
    args = parser.parse_args()
    source = args.repo.resolve() / SOURCE
    out = args.out.resolve(); out.mkdir(parents=True, exist_ok=False)
    copied = out / "ReaderSelectionRangeMapper.swift"; shutil.copyfile(source, copied)
    driver = out / "SelectionIdentityControls.swift"; driver.write_text(SWIFT, encoding="utf-8")
    cache = out / "module-cache"; cache.mkdir()
    executable = out / "reader-selection-controls"
    command = [args.swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library",
               "-module-cache-path", str(cache), str(copied), str(driver), "-o", str(executable)]
    version = subprocess.run([args.swiftc, "--version"], capture_output=True, text=True, check=True).stdout.strip()
    compiled = subprocess.run(command, capture_output=True, text=True)
    (out / "compile.log").write_text(compiled.stdout + compiled.stderr)
    result = {"scope": "complete original helper; controlled explicit provider; no current UI failure or native renderer acceptance claimed",
              "toolchain": version, "compiler_command": command, "compile_exit": compiled.returncode,
              "source_sha256": sha(copied), "harness_sha256": sha(Path(__file__)), "driver_sha256": sha(driver)}
    status = compiled.returncode
    if status == 0:
        ran = subprocess.run([str(executable), str(out / "SELECTION_EVIDENCE.json")], capture_output=True, text=True)
        (out / "test.log").write_text(ran.stdout + ran.stderr)
        print(ran.stdout, end=""); print(ran.stderr, end="", file=sys.stderr)
        result["run_exit"] = status = ran.returncode
        for line in ran.stdout.splitlines():
            if line.startswith("RESULT "): result.update(json.loads(line.removeprefix("RESULT ")))
        if (out / "SELECTION_EVIDENCE.json").exists(): result["selection_evidence_sha256"] = sha(out / "SELECTION_EVIDENCE.json")
    else:
        print(compiled.stdout + compiled.stderr, file=sys.stderr)
    result["source_unchanged_during_run"] = sha(source) == sha(copied)
    if not result["source_unchanged_during_run"]: status = 2
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))
    return status


if __name__ == "__main__":
    sys.exit(main())
