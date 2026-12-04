#!/usr/bin/env python3
"""Original selection equality through the original macOS session save path.

Reuse the accepted save runner's deterministic window receivers and the original
21-file manager/model/codec closure. Only the ApplicationSupport root is replaced,
reversibly, and the original AppDelegate save/keyWindow bodies are verbatim.
This is persistence/value proof, not rendered selection, native-window or timer
acceptance. No existing suite or real user ApplicationSupport data is executed.
"""

import argparse
import json
import pathlib
import platform
import subprocess
import time

import reader_session_migration_controls as shared
import session_save_retry_controls as save

MODEL = "Source/Features/Reader/Models/ReaderState.swift"
CASES = [f"{role}-{change}" for role in ["viewer", "search", "author"]
         for change in ["location", "length", "begin", "clear", "unchanged"]]
CASES += ["viewer-nil-unchanged", "background-tab"]

SCENARIOS = r'''
    static func selectedState(_ snapshot: TabStateSnapshot, _ mode: AppMode) -> ReaderState {
        switch mode {
        case .viewer: return snapshot.viewerState
        case .search: return snapshot.searchState
        case .narrator: return snapshot.authorState
        }
    }
    static func replaceState(_ snapshot: inout TabStateSnapshot, _ state: ReaderState, _ mode: AppMode) {
        switch mode {
        case .viewer: snapshot.viewerState = state
        case .search: snapshot.searchState = state
        case .narrator: snapshot.authorState = state
        }
    }
    static func withoutSelections(_ data: Data) throws -> NSDictionary {
        var root = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        var tabs = root["tabs"] as! [[String: Any]]
        for tabIndex in tabs.indices {
            for key in ["viewerState", "searchState", "authorState"] {
                var state = tabs[tabIndex][key] as! [String: Any]
                state.removeValue(forKey: "selectedRange")
                tabs[tabIndex][key] = state
            }
        }
        root["tabs"] = tabs
        return root as NSDictionary
    }
    static func app(_ windows: [MainWindow]) -> AppDelegate {
        let value = AppDelegate()
        let group = FixtureTabGroup(windows, selected: windows[0])
        for window in windows { window.tabGroup = group }
        value.NSApp.windows = windows
        value.NSApp.keyWindow = windows[0]
        value.mainWindowController = FixtureWindowController(windows[0])
        return value
    }
    static func run() throws {
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let role: AppMode = mode.hasPrefix("search-") || mode == "background-tab" ? .search
            : mode.hasPrefix("author-") ? .narrator : .viewer
        let targetTab = mode == "background-tab" ? 1 : 0
        let beforeRange: NSRange?
        let afterRange: NSRange?
        if mode.hasSuffix("-nil-unchanged") {
            beforeRange = nil; afterRange = nil
        } else if mode.hasSuffix("-begin") {
            beforeRange = nil; afterRange = NSRange(location: 2, length: 3)
        } else if mode.hasSuffix("-clear") {
            beforeRange = NSRange(location: 2, length: 3); afterRange = nil
        } else if mode.hasSuffix("-length") {
            beforeRange = NSRange(location: 2, length: 3); afterRange = NSRange(location: 2, length: 0)
        } else if mode.hasSuffix("-unchanged") {
            beforeRange = NSRange(location: 2, length: 3); afterRange = beforeRange
        } else {
            beforeRange = NSRange(location: 2, length: 3); afterRange = NSRange(location: 4, length: 3)
        }
        let changed = beforeRange != afterRange
        var tabs = [snapshot(11, mode: targetTab == 0 ? role : .viewer), snapshot(41, mode: .search)]
        var beforeState = selectedState(tabs[targetTab], role)
        beforeState.selectedRange = beforeRange
        replaceState(&tabs[targetTab], beforeState, role)
        let beforeSession = WindowTabsSession(selectedTabIndex: 0, tabs: tabs)
        var afterState = beforeState
        afterState.selectedRange = afterRange
        var afterTabs = tabs
        replaceState(&afterTabs[targetTab], afterState, role)
        let afterSession = WindowTabsSession(selectedTabIndex: 0, tabs: afterTabs)

        check("original state equality observes selection delta",
              (beforeState == afterState) == !changed)
        check("original session equality propagates selection delta",
              (beforeSession == afterSession) == !changed)
        let beforeEncoding = try encoded(beforeSession)
        let afterEncoding = try encoded(afterSession)
        check("fixture encodings differ only when range changes",
              (beforeEncoding != afterEncoding) == changed)
        check("fixture changes no other encoded field",
              try withoutSelections(beforeEncoding) == withoutSelections(afterEncoding))

        let windows = tabs.map(MainWindow.init)
        let value = app(windows)
        value.saveAllTabsSession()
        try require(value.observedLastSavedSession != nil && fm.fileExists(atPath: destination.path),
                    "Initial original save fixture failed")
        let before = try stamp(destination)
        let originalData = try Data(contentsOf: destination)
        // Only this one value input is changed; actual original export/save logic follows.
        windows[targetTab].splitVC.stateManager.setState(afterState, for: role)
        value.saveAllTabsSession()
        let after = try stamp(destination)
        let data = try Data(contentsOf: destination)
        let decoded = ReaderStateManager.loadTabsSession()
        check("original file changes bytes exactly for a changed range",
              (before.data != after.data) == changed)
        check("original atomic replacement occurs exactly for a changed range",
              (before.inode != after.inode) == changed)
        check("original manager reload retains two tabs and active selection",
              decoded?.tabs.count == 2 && decoded?.selectedTabIndex == 0)
        if let decoded, decoded.tabs.count == 2 {
            let actual = selectedState(decoded.tabs[targetTab], role)
            check("actual file reload has the new range", actual.selectedRange == afterRange)
            check("range stays isolated from the other tab",
                  selectedState(decoded.tabs[1 - targetTab], role).selectedRange
                    == selectedState(tabs[1 - targetTab], role).selectedRange)
            for otherMode in [AppMode.viewer, .search, .narrator] where otherMode != role {
                check("range stays isolated from mode\(otherMode.rawValue)",
                      selectedState(decoded.tabs[targetTab], otherMode).selectedRange
                        == selectedState(tabs[targetTab], otherMode).selectedRange)
            }
        } else {
            check("actual file reload has the new range", false)
            check("range stays isolated from the other tab", false)
            for otherMode in [AppMode.viewer, .search, .narrator] where otherMode != role {
                check("range stays isolated from mode\(otherMode.rawValue)", false)
            }
        }
        check("actual persisted non-selection payload stays unchanged",
              try withoutSelections(originalData) == withoutSelections(data))
        if let acknowledged = value.observedLastSavedSession, acknowledged.tabs.count == 2 {
            check("successful save acknowledges the exact range",
                  selectedState(acknowledged.tabs[targetTab], role).selectedRange == afterRange)
        } else {
            check("successful save acknowledges the exact range", false)
        }
        value.saveAllTabsSession()
        retained("subsequent unchanged save deduplicates", destination, after)
        observations["beforeRange"] = beforeRange.map(NSStringFromRange) ?? "nil"
        observations["afterRange"] = afterRange.map(NSStringFromRange) ?? "nil"
        observations["targetMode"] = String(role.rawValue)
        observations["targetTab"] = String(targetTab)
    }
    static func main() {
        var setupError: String?
        do { try run() } catch { setupError = String(describing: error) }
        let value = Evidence(mode: mode, checks: checks, observations: observations, setupError: setupError)
        do { try encoded(value).write(to: URL(fileURLWithPath: CommandLine.arguments[3])) }
        catch { print("Evidence write failed: \(error)"); exit(2) }
        let failed = checks.filter { !$0.passed }.count
        print("\(mode): \(checks.count - failed) passed, \(failed) failed, setupError=\(setupError ?? "none")")
        exit(failed == 0 && setupError == nil ? 0 : 1)
    }
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path, required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        raise SystemExit("Original AppKit model/codecs require macOS")
    args.output.mkdir(parents=True, exist_ok=False)
    helpers = shared.DRIVER[shared.DRIVER.index("    static let fm ="):shared.DRIVER.index("    static func seedLegacy")]
    driver = (shared.DRIVER[:shared.DRIVER.index("@main")] +
              "@main @MainActor\nstruct ReaderSelectionStateControls {\n" + helpers + SCENARIOS + "\n}\n")
    app_source = (args.repo / save.APP).read_text()
    methods = {marker: shared.declaration(app_source, marker) for marker in [save.KEY_MARKER, save.SAVE_MARKER]}
    assert app_source.count(save.CACHE_DECLARATION) == 1
    hosts = (save.HOSTS.replace("__CACHE_DECLARATION__", save.CACHE_DECLARATION)
             .replace("__KEY_DECLARATION__", methods[save.KEY_MARKER])
             .replace("__SAVE_DECLARATION__", methods[save.SAVE_MARKER]))
    original_manager = (args.repo / shared.MANAGER).read_bytes()
    manager = original_manager.decode()
    assert manager.count(shared.LOOKUP) == 1 and shared.ISOLATED_LOOKUP not in manager
    isolated = manager.replace(shared.LOOKUP, shared.ISOLATED_LOOKUP)
    assert isolated.replace(shared.ISOLATED_LOOKUP, shared.LOOKUP).encode() == original_manager
    compiled = []
    for source in shared.SOURCES:
        path = args.output / "original-source" / source
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(isolated.encode() if source == shared.MANAGER else (args.repo / source).read_bytes())
        compiled.append(path)
    original_app = args.output / "original-source" / save.APP
    original_app.parent.mkdir(parents=True, exist_ok=True)
    original_app.write_text(app_source)
    defaults = (args.repo / shared.DEFAULTS).read_text()
    key = 'private let key = "LastAppMode"'
    assert defaults.count(key) == 1
    markers = ["    var lastAppMode: AppMode {", "    var textViewFontName: String {", "    enum TextViewKeys {"]
    declarations = {marker: shared.declaration(defaults, marker) for marker in markers}
    defaults_copy = "import Foundation\n" + key + "\nextension UserDefaults {\n" + "\n\n".join(declarations.values()) + "\n}\n"
    for name, text in [("OriginalDefaultsDeclarations.swift", defaults_copy),
                       ("OriginalSaveMethodsWithHostBoundaries.swift", hosts),
                       ("ReaderSelectionStateControls.swift", driver)]:
        path = args.output / name
        path.write_text(text)
        compiled.append(path)
    harness_paths = [pathlib.Path(__file__), pathlib.Path(shared.__file__), pathlib.Path(save.__file__)]
    for path in harness_paths:
        (args.output / path.name).write_bytes(path.read_bytes())
    executable = args.output / "reader-selection-state-controls"
    command = [str(args.swiftc), "-j", "1", "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library",
               "-module-cache-path", str(args.output / "module-cache"), *map(str, compiled), "-o", str(executable)]
    started = time.time()
    build = subprocess.run(command, capture_output=True, text=True, timeout=120)
    (args.output / "compile.stdout").write_text(build.stdout)
    (args.output / "compile.stderr").write_text(build.stderr)
    result = {
        "started_at": started, "platform": platform.platform(), "compiler": str(args.swiftc),
        "compiler_binary_sha256": shared.digest(args.swiftc.resolve().read_bytes()),
        "compiler_version": subprocess.run([str(args.swiftc), "--version"], capture_output=True, text=True, check=True).stdout,
        "compile_command": command, "compile_returncode": build.returncode,
        "source_sha256": {path: shared.digest((args.repo / path).read_bytes()) for path in [*shared.SOURCES, shared.DEFAULTS, save.APP]},
        "harness_sha256": {path.name: shared.digest(path.read_bytes()) for path in harness_paths},
        "driver_sha256": shared.digest(driver.encode()), "compiled_manager_sha256": shared.digest(isolated.encode()),
        "host_boundary_template_sha256": shared.digest(save.HOSTS.encode()),
        "compiled_hosts_with_original_methods_sha256": shared.digest(hosts.encode()),
        "original_methods_sha256": {marker: shared.digest(value.encode()) for marker, value in methods.items()},
        "defaults_declarations_sha256": {name: shared.digest(value.encode()) for name, value in declarations.items()},
        "boundary": "Complete original21-file manager/model/codec closure, original defaults declarations/key; sole reversible ApplicationSupport-root substitution. Original AppDelegate save/keyWindow and private cache verbatim. Reused accepted deterministic window/app/controller receivers; only a selectedRange value input changes via original manager.setState. Real original equality, original session export/save/reload and actual disposable filesystem. No original UI selection/export callback, rendered selection, NSWindow, timer, OS lifecycle or full App execution.",
        "cases": [], "passed": 0, "failed": 0, "setup_errors": [],
    }
    if build.returncode == 0:
        for mode in CASES:
            fixture = args.output / "fixtures" / mode
            evidence = args.output / (mode + ".json")
            run = subprocess.run([str(executable), str(fixture), mode, str(evidence)], capture_output=True, text=True, timeout=30)
            (args.output / (mode + ".stdout")).write_text(run.stdout)
            (args.output / (mode + ".stderr")).write_text(run.stderr)
            item = json.loads(evidence.read_text()) if evidence.exists() else {"checks": [], "setupError": "Process produced no evidence"}
            item["exit_code"] = run.returncode
            result["cases"].append(item)
            result["passed"] += sum(check["passed"] for check in item["checks"])
            result["failed"] += sum(not check["passed"] for check in item["checks"])
            if item.get("setupError"):
                result["setup_errors"].append({"mode": mode, "error": item["setupError"]})
    result["finished_at"] = time.time()
    (args.output / "RESULT.json").write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
    print(json.dumps({key: result[key] for key in ["compile_returncode", "passed", "failed", "setup_errors", "finished_at"]}))
    raise SystemExit(0 if build.returncode == 0 and result["failed"] == 0 and not result["setup_errors"] and all(case["exit_code"] == 0 for case in result["cases"]) else 1)


if __name__ == "__main__":
    main()
