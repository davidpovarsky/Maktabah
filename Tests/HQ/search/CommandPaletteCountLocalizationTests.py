#!/usr/bin/env python3
"""Qualify the original command-count getter through its real Bundle.main resources.

Five complete original command-model files compile unchanged. The production
countLabel getter is inserted verbatim into a declared selection-value wrapper.
The executable runs inside an isolated app bundle with the actual complete
Localizable catalog compiled by xcstringstool. Separate processes select en/he
through their volatile argument domains; no user preference is written.
This is Foundation/resource qualification, not a SwiftUI event-loop/App test.
"""
import argparse
import hashlib
import json
import pathlib
import plistlib
import subprocess
import sys
import time

PALETTE = pathlib.Path("Source/ChavrusaText/Dependencies/CommandPalette/Sources/CommandPalette")
MODEL_PATHS = [
    PALETTE / "Model/Command.swift",
    PALETTE / "Model/CommandShortcut.swift",
    PALETTE / "Search/CommandPaletteResults.swift",
    PALETTE / "Search/CommandPaletteSelection.swift",
    PALETTE / "Search/FuzzyMatcher.swift",
]
VIEW_PATH = PALETTE / "Views/CommandPaletteView.swift"
CATALOG_PATH = pathlib.Path("Source/Localizable.xcstrings")
TEST_PATH = pathlib.Path("Tests/HQ/search/CommandPaletteCountLocalizationTests.py")

HARNESS = r'''
import Foundation

/// Explicit value wrapper; no SwiftUI lifecycle, action, recents or focus is executed.
@MainActor private struct CountProbe {
    let selection: CommandPaletteSelection
    func rendered() -> String { countLabel }

__ORIGINAL_GETTER__
}

@main private enum CountChecks {
    @MainActor static func main() throws {
        let args = ProcessInfo.processInfo.arguments
        guard let flag = args.firstIndex(of: "--fixture-language"),
              args.indices.contains(flag + 1),
              ["en", "he"].contains(args[flag + 1]) else { exit(2) }
        let language = args[flag + 1]
        var checks: [[String: Any]] = []
        func check(_ name: String, _ condition: Bool, actual: String, expected: String) {
            checks.append(["name": name, "passed": condition,
                           "actual": actual, "expected": expected])
        }

        let preferred = Bundle.main.preferredLocalizations
        check("bundle.preferred-language", preferred.first == language,
              actual: preferred.joined(separator: ","), expected: language)
        let witness = NSLocalizedString("Command palette", comment: "Existing production resource witness.")
        let expectedWitness = language == "he" ? "לוח הפקודות" : "Command palette"
        check("bundle.existing-catalog-key", witness == expectedWitness,
              actual: witness, expected: expectedWitness)

        func row(_ id: String, occurrence: Int) -> CommandPaletteRow {
            .command(CommandPaletteItem(id: "row-\(occurrence)",
                command: Command("Unexecuted command", id: id) {}))
        }
        func rows(_ ids: [String], header: Bool = false) -> [CommandPaletteRow] {
            let commands = ids.enumerated().map { row($0.element, occurrence: $0.offset) }
            return header ? [.header(id: "header", title: "Section")] + commands : commands
        }
        let fixtures: [(String, [CommandPaletteRow], Int)] = [
            ("empty", [], 0),
            ("headers-only", [.header(id: "h1", title: "One"), .header(id: "h2", title: "Two")], 0),
            ("one", rows(["A"]), 1),
            ("two", rows(["A", "B"]), 2),
            ("many", rows((0..<12).map { "command-\($0)" }), 12),
            ("duplicate-one", rows(["A", "A", "A"], header: true), 1),
            ("duplicate-two", rows(["A", "B", "A", "B"], header: true), 2),
            ("unicode-and-headers", rows(["ספר", "מקור", "תרגום", "ספר"], header: true), 3),
        ]
        for (name, rows, expectedCount) in fixtures {
            let probe = CountProbe(selection: CommandPaletteSelection(rows: rows))
            let actual = probe.rendered()
            let plain: String
            let isolated: String
            if language == "he", expectedCount == 1 {
                plain = "פקודה אחת"
                isolated = plain
            } else if language == "he", expectedCount == 2 {
                plain = "שתי פקודות"
                isolated = plain
            } else {
                let suffix = language == "he" ? " פקודות" :
                    (expectedCount == 1 ? " command" : " commands")
                plain = String(expectedCount) + suffix
                // Foundation may isolate an interpolated argument for bidi.
                // Accept only the complete numeric span in this exact position.
                isolated = "\u{2068}" + String(expectedCount) + "\u{2069}" + suffix
            }
            check("count." + name, actual == plain || actual == isolated,
                  actual: actual, expected: plain)
        }

        let failed = checks.filter { ($0["passed"] as? Bool) != true }.count
        let result: [String: Any] = [
            "language": language,
            "bundlePath": Bundle.main.bundlePath,
            "bundleIdentifier": Bundle.main.bundleIdentifier ?? "",
            "preferredLocalizations": preferred,
            "availableLocalizations": Bundle.main.localizations,
            "passed": checks.count - failed, "failed": failed, "checks": checks,
            "boundary": "Original getter + original selection/command values + real Bundle.main catalog. No mounted UI/actions/recents.",
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        exit(failed == 0 ? 0 : 1)
    }
}
'''

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def original_getter(source):
    marker = "    private var countLabel: String {"
    if source.count(marker) != 1:
        raise ValueError("Expected one original countLabel getter")
    start = source.index(marker)
    end = source.index("\n    }", start) + len("\n    }")
    return source[start:end], source[:start].count("\n") + 1

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--checkout", required=True, type=pathlib.Path)
    parser.add_argument("--output", required=True, type=pathlib.Path)
    parser.add_argument("--phase", required=True)
    parser.add_argument("--source-sha", required=True)
    parser.add_argument("--swiftc", required=True, type=pathlib.Path)
    args = parser.parse_args()
    if sys.platform != "darwin":
        parser.error("Actual Apple Foundation/SwiftUI models and xcstringstool are required.")
    root = args.checkout.resolve()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    started = time.time()
    outcome = {
        "phase": args.phase, "base": args.source_sha,
        "qualification": "Original getter and actual compiled Bundle.main resources; no mounted UI/native producer.",
        "startedAtUnix": started, "languages": {}, "commands": [],
    }
    rc = 2
    try:
        inputs_dir = output / "inputs"
        paths = MODEL_PATHS + [VIEW_PATH, CATALOG_PATH, TEST_PATH]
        inputs = []
        for relative in paths:
            source = root / relative
            target = inputs_dir / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(source.read_bytes())
            inputs.append({"path": str(relative), "bytes": target.stat().st_size,
                           "sha256": digest(target)})
        (output / "INPUTS.json").write_text(json.dumps(inputs, indent=2) + "\n")
        getter, line = original_getter((inputs_dir / VIEW_PATH).read_text())
        outcome["getter"] = {
            "line": line, "text": getter,
            "sha256": hashlib.sha256(getter.encode()).hexdigest(),
        }
        harness = output / "PaletteCountProbe.swift"
        harness.write_text(HARNESS.replace("__ORIGINAL_GETTER__", getter))
        outcome["harnessSHA256"] = digest(harness)

        bundle = output / "PaletteCountProbe.app"
        contents = bundle / "Contents"
        resources = contents / "Resources"
        executables = contents / "MacOS"
        resources.mkdir(parents=True)
        executables.mkdir()
        plist = {
            "CFBundleIdentifier": "org.otz.palettecount." + args.phase,
            "CFBundleName": "PaletteCountProbe",
            "CFBundleExecutable": "PaletteCountProbe",
            "CFBundlePackageType": "APPL",
            "CFBundleDevelopmentRegion": "en",
        }
        (contents / "Info.plist").write_bytes(plistlib.dumps(plist))

        def run(name, command, timeout):
            start = time.time()
            result = subprocess.run(command, capture_output=True, text=True, timeout=timeout)
            (output / (name + ".stdout")).write_text(result.stdout)
            (output / (name + ".stderr")).write_text(result.stderr)
            outcome["commands"].append({
                "name": name, "command": command, "exit": result.returncode,
                "seconds": round(time.time() - start, 6),
            })
            return result

        version = run("swift-version", [str(args.swiftc), "--version"], 10)
        outcome["swiftVersionRC"] = version.returncode
        sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
        outcome["sdk"] = sdk
        resource = run("resources", [
            "xcrun", "xcstringstool", "compile", str(inputs_dir / CATALOG_PATH),
            "--output-directory", str(resources),
        ], 30)
        outcome["resourceCompileRC"] = resource.returncode
        resource_files = sorted(p for p in resources.rglob("*") if p.is_file())
        (output / "RESOURCES.json").write_text(json.dumps([
            {"path": str(p.relative_to(resources)), "bytes": p.stat().st_size, "sha256": digest(p)}
            for p in resource_files
        ], indent=2) + "\n")
        if version.returncode or resource.returncode:
            rc = version.returncode or resource.returncode
        else:
            binary = executables / "PaletteCountProbe"
            command = [
                "/usr/bin/nice", "-n", "10", str(args.swiftc),
                "-parse-as-library", "-swift-version", "6", "-strict-concurrency=complete",
                "-warnings-as-errors", "-j", "1",
                "-sdk", sdk, "-target", "arm64-apple-macos15.0",
                "-module-cache-path", str(output / "module-cache"),
                *[str(inputs_dir / p) for p in MODEL_PATHS], str(harness),
                "-o", str(binary),
            ]
            (output / "COMPILE-COMMAND.json").write_text(json.dumps(command, indent=2) + "\n")
            compiled = run("compile", command, 90)
            outcome["compileRC"] = compiled.returncode
            rc = compiled.returncode
            if not compiled.returncode:
                outcome["binarySHA256"] = digest(binary)
                outcome["passed"] = 0
                outcome["failed"] = 0
                for language, locale in [("en", "en_US"), ("he", "he_IL")]:
                    result = run("run-" + language, [
                        str(binary), "--fixture-language", language,
                        "-AppleLanguages", "(" + language + ")",
                        "-AppleLocale", locale,
                    ], 20)
                    rc = rc or result.returncode
                    actual = json.loads(result.stdout)
                    checks = actual.get("checks")
                    if not isinstance(checks, list) or len(checks) != 10:
                        raise ValueError("Expected ten actual checks for " + language)
                    if len({row["name"] for row in checks}) != len(checks):
                        raise ValueError("Duplicate actual check names")
                    passed = sum(row.get("passed") is True for row in checks)
                    failed = len(checks) - passed
                    if passed != actual["passed"] or failed != actual["failed"]:
                        raise ValueError("Actual check count mismatch")
                    if failed and result.returncode == 0:
                        raise ValueError("Runtime exit did not propagate failed checks")
                    outcome["languages"][language] = {
                        "runtimeRC": result.returncode, "passed": passed, "failed": failed,
                        "preferredLocalizations": actual["preferredLocalizations"],
                        "bundlePath": actual["bundlePath"],
                        "failedChecks": [row["name"] for row in checks if not row["passed"]],
                    }
                    outcome["passed"] += passed
                    outcome["failed"] += failed
                rc = rc or (1 if outcome["failed"] else 0)

        outcome["inputHashesUnchanged"] = all(
            digest(inputs_dir / row["path"]) == row["sha256"]
            and digest(root / row["path"]) == row["sha256"]
            for row in inputs
        )
        if not outcome["inputHashesUnchanged"]:
            rc = 2
    except Exception as error:
        outcome["exception"] = repr(error)
        rc = rc or 2
    finally:
        outcome["durationSeconds"] = round(time.time() - started, 6)
        outcome["harnessRC"] = rc
        (output / "RESULT.json").write_text(json.dumps(outcome, ensure_ascii=False, indent=2) + "\n")
        print(json.dumps({k: v for k, v in outcome.items() if k not in ("getter", "commands")}, ensure_ascii=False))
    return rc

if __name__ == "__main__":
    sys.exit(main())
