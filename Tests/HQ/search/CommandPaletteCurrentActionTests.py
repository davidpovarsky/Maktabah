#!/usr/bin/env python3
"""Execute the original palette dispatch methods with real original command models.

This is a bounded Apple component regression, not a SwiftUI event-loop/UI test.
The production methods are extracted verbatim from the supplied view source.
Recents persistence and view dismissal are explicit in-memory callback boundaries.
The original Command, Shortcut, Results, Selection and FuzzyMatcher files compile
unchanged; all rows use the empty-query path, so no text matching is executed.
"""
import argparse
import hashlib
import json
import pathlib
import re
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

HARNESS = r'''
import Foundation

@MainActor private final class ActionEvents {
    var fired: [String] = []
    var recordedIDs: [String] = []
    var recordedTitles: [String] = []
    var order: [String] = []
}

/// The original view's persistence callback is a declared, memory-only boundary.
@MainActor private final class RecentsBoundary {
    let events: ActionEvents
    init(_ events: ActionEvents) { self.events = events }
    func record(_ command: Command) {
        events.recordedIDs.append(command.id)
        events.recordedTitles.append(command.title)
        events.order.append("record:" + command.id)
    }
}

@MainActor private struct PaletteDispatchProbe {
    let isActive: Bool
    let commands: [Command]
    let selection: CommandPaletteSelection
    let recents: RecentsBoundary
    let onDismiss: () -> Void

    func keyboard() { runSelection() }
    func click(_ item: CommandPaletteItem) { run(item) }

__ORIGINAL_METHODS__
}

@main private enum CurrentActionChecks {
    @MainActor static func main() {
        var passed = 0
        var failed = 0
        func check(_ value: Bool, _ name: String) {
            if value {
                passed += 1
                print("PASS " + name)
            } else {
                failed += 1
                print("FAIL " + name)
            }
        }

        let scenarios = [
            "unchanged",
            "equal-metadata-new-action",
            "removed",
            "same-title-different-id",
            "same-id-new-title",
            "reordered-same-title",
            "inactive",
            "recent-unicode-id"
        ]
        for route in ["keyboard", "click"] {
            for scenario in scenarios {
                let events = ActionEvents()
                func command(_ id: String, _ title: String, _ revision: String) -> Command {
                    Command(title, id: id, section: "Books") {
                        events.fired.append(revision)
                        events.order.append("action:" + revision)
                    }
                }

                var selectedID = "target"
                var expectedTitle = "Book"
                var shown = [command("target", "Book", "old")]
                var current = shown
                var expectedAction: String? = "old"
                var active = true
                var recentIDs: [String] = []

                switch scenario {
                case "equal-metadata-new-action":
                    current = [command("target", "Book", "new")]
                    expectedAction = "new"
                    // This is why the view's onChange(of: commands) does not
                    // replace a retained row when only its action changes.
                    check(shown == current, route + "/metadata-equality-excludes-action")
                case "removed":
                    current = []
                    expectedAction = nil
                case "same-title-different-id":
                    current = [command("other", "Book", "other")]
                    expectedAction = nil
                case "same-id-new-title":
                    current = [command("target", "Updated Book", "new")]
                    expectedTitle = "Updated Book"
                    expectedAction = "new"
                case "reordered-same-title":
                    shown = [command("first", "Same", "old-first"), command("target", "Same", "old")]
                    current = [command("target", "Same", "new"), command("first", "Same", "new-first")]
                    expectedTitle = "Same"
                    expectedAction = "new"
                case "inactive":
                    current = [command("target", "Book", "new")]
                    active = false
                    expectedAction = nil
                case "recent-unicode-id":
                    selectedID = "book:מסכת/א"
                    expectedTitle = "משנה"
                    shown = [command("book:מסכת/א", "משנה", "old")]
                    current = [
                        command("book:מסכת", "משנה", "other"),
                        command("book:מסכת/א", "משנה", "new")
                    ]
                    recentIDs = [selectedID]
                    expectedAction = "new"
                default:
                    precondition(scenario == "unchanged")
                }

                let rows = CommandPaletteResults.rows(for: CommandPaletteResults.sections(
                    for: "", in: shown, recentIDs: recentIDs))
                var selection = CommandPaletteSelection(rows: rows)
                if recentIDs.isEmpty {
                    precondition(selection.select(commandID: selectedID))
                } else {
                    precondition(selection.select(rowID: "recent/" + selectedID))
                }
                guard let retainedItem = selection.selectedItem else {
                    preconditionFailure("The original selection must retain the shown command")
                }
                precondition(retainedItem.command.id == selectedID)

                let probe = PaletteDispatchProbe(
                    isActive: active,
                    commands: current,
                    selection: selection,
                    recents: RecentsBoundary(events),
                    onDismiss: { events.order.append("dismiss") }
                )
                if route == "keyboard" {
                    probe.keyboard()
                } else {
                    probe.click(retainedItem)
                }

                let name = route + "/" + scenario
                let expectedFired = expectedAction.map { [$0] } ?? []
                let expectedIDs = expectedAction == nil ? [] : [selectedID]
                let expectedTitles = expectedAction == nil ? [] : [expectedTitle]
                let expectedOrder = expectedAction.map {
                    ["record:" + selectedID, "dismiss", "action:" + $0]
                } ?? []
                check(events.fired == expectedFired, name + "/current-action-only")
                check(events.recordedIDs == expectedIDs && events.recordedTitles == expectedTitles,
                      name + "/current-command-recorded")
                check(events.order == expectedOrder, name + "/record-dismiss-action-order")
            }
        }

        // A keyboard submission without a selected command never falls back to
        // an arbitrary current command or dismisses the user's palette.
        for active in [false, true] {
            let events = ActionEvents()
            let current = Command("Available", id: "available") {
                events.fired.append("unexpected")
                events.order.append("action:unexpected")
            }
            let probe = PaletteDispatchProbe(
                isActive: active,
                commands: [current],
                selection: CommandPaletteSelection(rows: []),
                recents: RecentsBoundary(events),
                onDismiss: { events.order.append("dismiss") }
            )
            probe.keyboard()
            let name = "empty-selection/active-\(active)"
            check(events.fired.isEmpty, name + "/no-action")
            check(events.recordedIDs.isEmpty && events.recordedTitles.isEmpty, name + "/no-recents")
            check(events.order.isEmpty, name + "/no-dismiss")
        }

        print("SUMMARY pass=\(passed) fail=\(failed)")
        exit(failed == 0 ? 0 : 1)
    }
}
'''

def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def method(source, signature):
    # Only the exact complete original method is admitted; no rewritten body.
    pattern = r"(?ms)^    " + re.escape(signature) + r" \{.*?^    \}"
    matches = list(re.finditer(pattern, source))
    if len(matches) != 1:
        raise ValueError("Expected exactly one original method: " + signature)
    found = matches[0]
    return found.group(), source[:found.start()].count("\n") + 1

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--checkout", required=True, type=pathlib.Path)
    parser.add_argument("--view-source", type=pathlib.Path)
    parser.add_argument("--output", required=True, type=pathlib.Path)
    parser.add_argument("--module-cache", required=True, type=pathlib.Path)
    parser.add_argument("--swiftc", required=True, type=pathlib.Path)
    args = parser.parse_args()
    if sys.platform != "darwin":
        parser.error("This regression retains the original SwiftUI Shortcut and requires Apple Swift.")
    root = args.checkout.resolve()
    view = (args.view_source or root / VIEW_PATH).resolve()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    args.module_cache.mkdir(parents=True, exist_ok=True)
    started = time.time()
    outcome = {
        "scope": "original palette dispatch component; not SwiftUI UI or app acceptance",
        "view": str(view),
        "viewSHA256": sha256(view),
        "boundaries": ["in-memory recents callback", "dismiss callback"],
        "matchingExecuted": False,
        "startedAtUnix": started,
    }
    rc = 2
    try:
        source = view.read_text(encoding="utf-8")
        snippets = [
            method(source, "private func runSelection()"),
            method(source, "private func run(_ item: CommandPaletteItem)"),
        ]
        outcome["originalMethods"] = [
            {"line": line, "sha256": hashlib.sha256(text.encode()).hexdigest(), "text": text}
            for text, line in snippets
        ]
        harness = output / "PaletteDispatchProbe.swift"
        harness.write_text(
            HARNESS.replace("__ORIGINAL_METHODS__", "\n\n".join(text for text, _ in snippets)),
            encoding="utf-8"
        )
        sources = [root / path for path in MODEL_PATHS]
        inputs = [{"path": str(path), "sha256": sha256(path)} for path in sources + [view, harness, pathlib.Path(__file__).resolve()]]
        (output / "INPUTS.json").write_text(json.dumps(inputs, indent=2) + "\n")
        version = subprocess.run([str(args.swiftc), "--version"], capture_output=True, text=True, timeout=10)
        (output / "swift-version.txt").write_text(version.stdout + version.stderr)
        outcome["swiftVersionRC"] = version.returncode
        binary = output / "palette-dispatch-checks"
        command = [
            "/usr/bin/nice", "-n", "10", str(args.swiftc),
            "-parse-as-library", "-swift-version", "6", "-strict-concurrency=complete",
            "-warnings-as-errors", "-module-cache-path", str(args.module_cache.resolve()),
            *map(str, sources), str(harness), "-o", str(binary)
        ]
        (output / "COMMAND.json").write_text(json.dumps(command, indent=2) + "\n")
        compiled = subprocess.run(command, capture_output=True, text=True, timeout=90)
        (output / "compile.stdout").write_text(compiled.stdout)
        (output / "compile.stderr").write_text(compiled.stderr)
        outcome["compileRC"] = compiled.returncode
        if compiled.returncode == 0:
            ran = subprocess.run([str(binary)], capture_output=True, text=True, timeout=20)
            (output / "run.stdout").write_text(ran.stdout)
            (output / "run.stderr").write_text(ran.stderr)
            outcome["runRC"] = ran.returncode
            summary = re.findall(r"^SUMMARY pass=(\d+) fail=(\d+)$", ran.stdout, re.M)
            if len(summary) != 1:
                raise ValueError("Expected one actual runtime summary")
            outcome["passed"], outcome["failed"] = map(int, summary[0])
            outcome["inputHashesUnchanged"] = all(sha256(pathlib.Path(row["path"])) == row["sha256"] for row in inputs)
            rc = ran.returncode if outcome["inputHashesUnchanged"] else 2
        else:
            rc = compiled.returncode
    except Exception as error:
        outcome["exception"] = str(error)
    finally:
        outcome["durationSeconds"] = round(time.time() - started, 6)
        outcome["harnessRC"] = rc
        (output / "RESULT.json").write_text(json.dumps(outcome, ensure_ascii=False, indent=2) + "\n")
        print(json.dumps({k: v for k, v in outcome.items() if k != "originalMethods"}, ensure_ascii=False))
    return rc

if __name__ == "__main__":
    sys.exit(main())
