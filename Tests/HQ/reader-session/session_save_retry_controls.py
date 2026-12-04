#!/usr/bin/env python3
"""Original AppDelegate save method, actual persistence, isolated window hosts.

The complete original saveAllTabsSession and keyWindow declarations are extracted
verbatim. Window/application/controller hosts expose deterministic inputs only;
they are not AppKit-window or lifecycle evidence. Persistence, all state models,
and codecs are the original full sources, reusing the existing migration runner's
source list, exact directory substitution, defaults declarations, and assertions.
"""

import argparse
import json
import pathlib
import platform
import subprocess
import time

import reader_session_migration_controls as shared

APP = "Source/UI/macOS/AppDelegate.swift"
SAVE_MARKER = "    func saveAllTabsSession() {"
KEY_MARKER = "    fileprivate var keyWindow: MainWindow? {"
CACHE_DECLARATION = "    private var lastSavedSession: WindowTabsSession?"

HOSTS = r'''import AppKit
import Foundation

// Explicit window-provider boundary: these are deterministic reference objects,
// not native windows. No NSApplication initialization, UI or run loop is tested.
@MainActor class FixtureWindow: NSObject {}
@MainActor final class MainWindow: FixtureWindow {
    let splitVC: FixtureSplitController
    var tabGroup: FixtureTabGroup?
    init(_ snapshot: TabStateSnapshot) {
        splitVC = FixtureSplitController(snapshot)
        super.init()
    }
}
@MainActor final class FixtureTabGroup {
    var windows: [FixtureWindow]
    var selectedWindow: FixtureWindow?
    init(_ windows: [FixtureWindow], selected: FixtureWindow? = nil) {
        self.windows = windows
        selectedWindow = selected
    }
}
@MainActor final class FixtureWindowController {
    var window: FixtureWindow?
    init(_ window: FixtureWindow?) { self.window = window }
}
@MainActor final class FixtureApplication {
    var windows: [FixtureWindow] = []
    var keyWindow: FixtureWindow?
}
@MainActor final class FixtureSplitController {
    let stateManager = ReaderStateManager()
    var currentMode: AppMode
    var suppliedComponents: [ReaderStateComponent?] = []
    init(_ snapshot: TabStateSnapshot) {
        currentMode = snapshot.currentMode
        stateManager.importTabSnapshot(snapshot)
    }
    func components(for mode: AppMode) -> [ReaderStateComponent?] {
        precondition(mode == currentMode, "Unexpected component mode")
        return suppliedComponents
    }
}
@MainActor final class FixturePageComponent: ReaderStateComponent {
    let page: Int
    private(set) var updateCount = 0
    init(_ page: Int) { self.page = page }
    func updateState(_ state: inout ReaderState) {
        updateCount += 1
        state.currentPage = page
    }
    func restore(from state: ReaderState) { preconditionFailure("Unexpected restore boundary") }
    func cleanUpState() { preconditionFailure("Unexpected cleanup boundary") }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    // Only host acquisition is substituted; the two original method bodies and
    // original private cache declaration below are inserted without alteration.
    let NSApp = FixtureApplication()
    var mainWindowController: FixtureWindowController!
__CACHE_DECLARATION__
__KEY_DECLARATION__
__SAVE_DECLARATION__
    var observedLastSavedSession: WindowTabsSession? { lastSavedSession }
    func scheduleSessionSave() { preconditionFailure("Untested lifecycle callback") }
}
@MainActor class ReusableFunc {
    static func showAlert(title: String, message: String) {
        preconditionFailure("Unexpected alert boundary")
    }
}
'''

SCENARIOS = r'''
    static func app(_ windows: [MainWindow], selected: MainWindow? = nil) -> AppDelegate {
        let value = AppDelegate()
        let group = FixtureTabGroup(windows, selected: selected ?? windows.first)
        for window in windows { window.tabGroup = group }
        value.NSApp.windows = windows
        value.NSApp.keyWindow = selected ?? windows.first
        value.mainWindowController = FixtureWindowController(windows.first)
        return value
    }
    static func decodedFile() -> WindowTabsSession? {
        guard let data = try? Data(contentsOf: destination) else { return nil }
        return try? JSONDecoder().decode(WindowTabsSession.self, from: data)
    }
    static func blockFirstWrite() throws -> URL {
        try fm.createDirectory(at: destination, withIntermediateDirectories: false)
        let child = destination.appendingPathComponent("owned-blocker.txt")
        try Data("Only a disposable test write blocker".utf8).write(to: child)
        return child
    }
    static func verifySelected(_ value: AppDelegate, expected: WindowTabsSession, _ label: String) {
        value.saveAllTabsSession()
        let disk = decodedFile()
        check(label + " selected index", disk?.selectedTabIndex == expected.selectedTabIndex)
        check(label + " ordered tab identities",
              disk?.tabs.map { $0.viewerState.currentBook?.id } == expected.tabs.map { $0.viewerState.currentBook?.id })
        check(label + " selected modes", disk?.tabs.map(\.currentModeRaw) == expected.tabs.map(\.currentModeRaw))
        check(label + " cache acknowledged", value.observedLastSavedSession == expected)
    }
    static func run() throws {
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        switch mode {
        case "first-write-retry":
            let tabs = [snapshot(11, mode: .viewer), snapshot(31, mode: .search)]
            let windows = tabs.map(MainWindow.init)
            let value = app(windows, selected: windows[1])
            let expected = WindowTabsSession(selectedTabIndex: 1, tabs: tabs)
            let child = try blockFirstWrite()
            let before = try stamp(child)
            value.saveAllTabsSession()
            check("failed first save leaves acknowledgement unset", value.observedLastSavedSession == nil)
            check("failed first save has no durable session", decodedFile() == nil)
            retained("first-save blocker", child, before)
            value.saveAllTabsSession()
            check("repeated blocked save remains unacknowledged", value.observedLastSavedSession == nil)
            retained("repeated-save blocker", child, before)
            try fm.removeItem(at: destination)
            value.saveAllTabsSession()
            verifySession(decodedFile(), expected, "same-state first-save retry")
            check("successful retry acknowledges current session", value.observedLastSavedSession == expected)
            if let saved = try? stamp(destination) {
                recordStamp("retried-session", saved)
                value.saveAllTabsSession()
                retained("same session after durable retry", destination, saved)
            } else {
                check("same session after durable retry bytes retained", false)
                check("same session after durable retry inode retained", false)
            }
        case "replacement-write-retry":
            let original = snapshot(51, mode: .viewer)
            let window = MainWindow(original)
            let value = app([window])
            let originalSession = WindowTabsSession(selectedTabIndex: 0, tabs: [original])
            value.saveAllTabsSession()
            try require(decodedFile() == originalSession, "Initial real session must be durable")
            let before = try stamp(destination)
            recordStamp("original-session", before)
            var updated = original
            updated.viewerState.currentPage = 900
            window.splitVC.stateManager.importTabSnapshot(updated)
            let expected = WindowTabsSession(selectedTabIndex: 0, tabs: [updated])
            try fm.setAttributes([.immutable: true], ofItemAtPath: destination.path)
            defer { try? fm.setAttributes([.immutable: false], ofItemAtPath: destination.path) }
            let flags = try fm.attributesOfItem(atPath: destination.path)
            try require((flags[.immutable] as? NSNumber)?.boolValue == true, "Disposable target must be immutable")
            value.saveAllTabsSession()
            retained("failed replacement preserves previous file", destination, before)
            check("failed replacement retains prior acknowledgement", value.observedLastSavedSession == originalSession)
            check("failed replacement retains prior durable session", decodedFile() == originalSession)
            try fm.setAttributes([.immutable: false], ofItemAtPath: destination.path)
            value.saveAllTabsSession()
            verifySession(decodedFile(), expected, "same-state replacement retry")
            check("replacement retry acknowledges new session", value.observedLastSavedSession == expected)
            if let saved = try? stamp(destination) {
                recordStamp("replacement-session", saved)
                check("retry updates prior durable bytes", saved.data != before.data)
                value.saveAllTabsSession()
                retained("same session after replacement retry", destination, saved)
            }
        case "successful-dedup-and-change":
            let tab = snapshot(71, mode: .narrator)
            let window = MainWindow(tab)
            let value = app([window])
            let expected = WindowTabsSession(selectedTabIndex: 0, tabs: [tab])
            value.saveAllTabsSession()
            verifySession(decodedFile(), expected, "initial normal save")
            check("normal save acknowledges", value.observedLastSavedSession == expected)
            let before = try stamp(destination)
            value.saveAllTabsSession()
            retained("unchanged normal state is deduplicated", destination, before)
            var updated = tab
            updated.authorState.currentPage = 1234
            window.splitVC.stateManager.importTabSnapshot(updated)
            let changed = WindowTabsSession(selectedTabIndex: 0, tabs: [updated])
            value.saveAllTabsSession()
            check("changed state remains durable", decodedFile() == changed)
            check("changed state acknowledges", value.observedLastSavedSession == changed)
            let after = try stamp(destination)
            check("changed state updates stored bytes", before.data != after.data)
            value.saveAllTabsSession()
            retained("unchanged changed state is deduplicated", destination, after)
        case "encoder-failure":
            let original = snapshot(91)
            let window = MainWindow(original)
            let value = app([window])
            let expected = WindowTabsSession(selectedTabIndex: 0, tabs: [original])
            value.saveAllTabsSession()
            try require(decodedFile() == expected, "Encoder control needs a durable original")
            let before = try stamp(destination)
            var invalid = original
            invalid.searchState.scrollPosition = CGPoint(x: CGFloat.nan, y: 1)
            window.splitVC.stateManager.importTabSnapshot(invalid)
            value.saveAllTabsSession()
            retained("encoder failure preserves durable file", destination, before)
            check("encoder failure retains prior acknowledgement", value.observedLastSavedSession == expected)
            check("encoder failure retains prior decoded session", decodedFile() == expected)
            window.splitVC.stateManager.importTabSnapshot(original)
            value.saveAllTabsSession()
            retained("returning to acknowledged state needs no rewrite", destination, before)
        case "no-window":
            let value = AppDelegate()
            value.saveAllTabsSession()
            check("no window leaves cache empty", value.observedLastSavedSession == nil)
            check("no window creates no session", !fm.fileExists(atPath: destination.path))
            let foreign = FixtureWindow()
            value.NSApp.windows = [foreign]
            value.NSApp.keyWindow = foreign
            value.mainWindowController = FixtureWindowController(foreign)
            value.saveAllTabsSession()
            check("no compatible window leaves cache empty", value.observedLastSavedSession == nil)
            check("no compatible window creates no session", !fm.fileExists(atPath: destination.path))
        case "window-selection-controls":
            let tabs = [snapshot(111, mode: .viewer), snapshot(131, mode: .search), snapshot(151, mode: .narrator)]
            let windows = tabs.map(MainWindow.init)
            let value = app(windows, selected: windows[2])
            verifySelected(value, expected: .init(selectedTabIndex: 2, tabs: tabs), "key window")
            value.NSApp.keyWindow = nil
            windows[0].tabGroup?.selectedWindow = windows[1]
            verifySelected(value, expected: .init(selectedTabIndex: 1, tabs: tabs), "group selected window")
            windows[0].tabGroup?.selectedWindow = nil
            value.mainWindowController = FixtureWindowController(windows[2])
            verifySelected(value, expected: .init(selectedTabIndex: 2, tabs: tabs), "main controller")
            value.mainWindowController = nil
            value.NSApp.windows = [FixtureWindow(), windows[0], windows[1], windows[2]]
            verifySelected(value, expected: .init(selectedTabIndex: 0, tabs: tabs), "application first compatible window")
            windows[0].tabGroup?.selectedWindow = MainWindow(snapshot(200))
            verifySelected(value, expected: .init(selectedTabIndex: 0, tabs: tabs), "selected window outside group")
            let single = MainWindow(snapshot(211))
            single.tabGroup = FixtureTabGroup([FixtureWindow()])
            let one = AppDelegate()
            one.NSApp.windows = [single]
            verifySelected(one, expected: .init(selectedTabIndex: 0, tabs: [snapshot(211)]), "empty compatible group")
        case "original-component-export":
            let tab = snapshot(231, mode: .search)
            let window = MainWindow(tab)
            let component = FixturePageComponent(451)
            window.splitVC.suppliedComponents = [nil, component]
            let value = app([window])
            var expectedTab = tab
            expectedTab.searchState.currentPage = 451
            let expected = WindowTabsSession(selectedTabIndex: 0, tabs: [expectedTab])
            value.saveAllTabsSession()
            verifySession(decodedFile(), expected, "original component snapshot export")
            check("original component update invoked once", component.updateCount == 1)
            check("original in-memory active mode updated", window.splitVC.stateManager.getState(for: .search).currentPage == 451)
            check("original in-memory viewer mode preserved", window.splitVC.stateManager.getState(for: .viewer) == tab.viewerState)
            check("original in-memory author mode preserved", window.splitVC.stateManager.getState(for: .narrator) == tab.authorState)
        default: throw SetupError.invalid("Unknown case: \(mode)")
        }
    }
'''

CASES = ["first-write-retry", "replacement-write-retry", "successful-dedup-and-change",
         "encoder-failure", "no-window", "window-selection-controls", "original-component-export"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path, required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        raise SystemExit("The actual original AppKit model codecs require macOS")
    args.output.mkdir(parents=True, exist_ok=False)
    (args.output / "session_save_retry_controls.py").write_bytes(pathlib.Path(__file__).read_bytes())
    (args.output / "reader_session_migration_controls.py").write_bytes(pathlib.Path(shared.__file__).read_bytes())
    original = (args.repo / shared.MANAGER).read_bytes()
    manager = original.decode()
    assert manager.count(shared.LOOKUP) == 1 and shared.ISOLATED_LOOKUP not in manager
    isolated = manager.replace(shared.LOOKUP, shared.ISOLATED_LOOKUP)
    assert isolated.replace(shared.ISOLATED_LOOKUP, shared.LOOKUP).encode() == original
    app = (args.repo / APP).read_text()
    save = shared.declaration(app, SAVE_MARKER)
    key_window = shared.declaration(app, KEY_MARKER)
    assert app.count(CACHE_DECLARATION) == 1
    hosts = HOSTS.replace("__CACHE_DECLARATION__", CACHE_DECLARATION).replace("__KEY_DECLARATION__", key_window).replace("__SAVE_DECLARATION__", save)
    helpers = shared.DRIVER[shared.DRIVER.index("    static let fm ="):shared.DRIVER.index("    static func seedLegacy")]
    driver = (shared.DRIVER[:shared.DRIVER.index("@main")] + "@main @MainActor\nstruct SessionSaveRetryControls {\n" +
              helpers + SCENARIOS + shared.declaration(shared.DRIVER, "    static func main() {") + "\n}\n")
    compiled = []
    for source in shared.SOURCES:
        path = args.output / "original-source" / source
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(isolated.encode() if source == shared.MANAGER else (args.repo / source).read_bytes())
        compiled.append(path)
    app_copy = args.output / "original-source" / APP
    app_copy.parent.mkdir(parents=True, exist_ok=True)
    app_copy.write_text(app)
    defaults = (args.repo / shared.DEFAULTS).read_text()
    defaults_key = 'private let key = "LastAppMode"'
    assert defaults.count(defaults_key) == 1
    markers = ["    var lastAppMode: AppMode {", "    var textViewFontName: String {", "    enum TextViewKeys {"]
    declarations = {marker: shared.declaration(defaults, marker) for marker in markers}
    defaults_copy = "import Foundation\n" + defaults_key + "\nextension UserDefaults {\n" + "\n\n".join(declarations.values()) + "\n}\n"
    for name, text in [("OriginalDefaultsDeclarations.swift", defaults_copy), ("OriginalSaveMethodWithHostBoundaries.swift", hosts),
                       ("SessionSaveRetryControls.swift", driver)]:
        path = args.output / name
        path.write_text(text)
        compiled.append(path)
    executable = args.output / "session-save-retry-controls"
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
        "source_sha256": {path: shared.digest((args.repo / path).read_bytes()) for path in [*shared.SOURCES, shared.DEFAULTS, APP]},
        "harness_sha256": shared.digest(pathlib.Path(__file__).read_bytes()),
        "shared_harness_sha256": shared.digest(pathlib.Path(shared.__file__).read_bytes()),
        "driver_sha256": shared.digest(driver.encode()), "compiled_manager_sha256": shared.digest(isolated.encode()),
        "host_boundary_template_sha256": shared.digest(HOSTS.encode()),
        "compiled_hosts_with_original_methods_sha256": shared.digest(hosts.encode()),
        "save_method_sha256": shared.digest(save.encode()), "key_window_sha256": shared.digest(key_window.encode()),
        "defaults_declarations_sha256": {name: shared.digest(value.encode()) for name, value in declarations.items()},
        "boundary": "Complete verbatim original saveAllTabsSession and keyWindow plus private cache declaration; deterministic reference window/app/split/controller input hosts, one original ReaderStateComponent protocol fixture and read-only cache observation. Original real ReaderStateManager and all 20 other full model/codec sources; sole reversible ApplicationSupport-root substitution; original three defaults declarations/key. Actual disposable filesystem/atomic writes/immutable target and JSON codecs, not persistence doubles. Unused lifecycle/alert callbacks fail fast. No AppKit-window, UI, timer, App lifecycle or full-App acceptance.",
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
    raise SystemExit(0 if build.returncode == 0 and result["failed"] == 0 and not result["setup_errors"] else 1)


if __name__ == "__main__":
    main()
