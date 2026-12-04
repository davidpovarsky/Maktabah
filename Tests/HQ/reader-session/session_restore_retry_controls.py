#!/usr/bin/env python3
"""Original restore/save/new-window control flow with actual session persistence.

Seven complete AppDelegate methods are extracted verbatim. Deterministic window,
application and SplitVC receivers are explicit input/output boundaries; they are
not real AppKit windows. The original manager/model/codec closure and filesystem
remain real. The actual original activation main-queue callback is drained.
"""

import argparse
import json
import pathlib
import platform
import subprocess
import time

import reader_session_migration_controls as shared

APP = "Source/UI/macOS/AppDelegate.swift"
METHODS = [
    "    fileprivate var keyWindow: MainWindow? {",
    "    func registerWindowController(_ wc: WindowController) {",
    "    func saveAllTabsSession() {",
    "    func restorePersistedState(_ window: MainWindow?) {",
    "    private func configureRestoredWindow(_ window: MainWindow, with snapshot: TabStateSnapshot) {",
    "    private func activateWindow(_ activeWindow: MainWindow, firstWindow: MainWindow) {",
    "    func newWindow(_ sender: Any, restoreState: Bool, mode: AppMode? = nil) {",
]
CACHE = "    private var lastSavedSession: WindowTabsSession?"
CONTROLLERS = "    fileprivate var windowControllers = Set<WindowController>()"

HOSTS = r'''import AppKit
import Foundation
import OSLog
import Dispatch

// Window-server and UI construction boundary. These reference objects expose the
// original call shapes and retain deterministic inputs; they never render UI.
@MainActor class FixtureWindow: NSObject {
    private(set) var requestedFrameAutosaveName: String?
    @discardableResult func setFrameAutosaveName(_ name: String) -> Bool {
        requestedFrameAutosaveName = name
        return true
    }
}
@MainActor final class FixtureApplication {
    var windows: [FixtureWindow] = []
    var keyWindow: FixtureWindow?
}
@MainActor final class FixtureTabGroup {
    var windows: [FixtureWindow]
    var selectedWindow: FixtureWindow?
    init(_ windows: [FixtureWindow]) { self.windows = windows }
}
@MainActor final class FixtureSidebarItem { var isCollapsed = false }
@MainActor final class FixtureSplitController {
    let stateManager = ReaderStateManager()
    var currentMode: AppMode = .viewer
    let sidebarItem = FixtureSidebarItem()
    private(set) var autoSaveSetupCalls = 0
    func components(for mode: AppMode) -> [ReaderStateComponent?] {
        precondition(mode == currentMode, "Unexpected original component mode")
        return []
    }
    func setupForMode(_ mode: AppMode) { currentMode = mode }
    func setupAutoSave() { autoSaveSetupCalls += 1 }
}
@MainActor final class MainWindow: FixtureWindow {
    let splitVC = FixtureSplitController()
    weak var application: FixtureApplication?
    weak var windowController: NSObject?
    var tabGroup: FixtureTabGroup?
    private(set) var setupRequests: [(AppMode?, Bool)] = []
    private(set) var setupViewCalls = 0
    private(set) var displayCalls = 0
    private(set) var activationCalls = 0
    func setupContentView(mode: AppMode? = nil, restoreState: Bool) {
        setupRequests.append((mode, restoreState))
    }
    func setupView() { setupViewCalls += 1 }
    func displayIfNeeded() { displayCalls += 1 }
    func makeKeyAndOrderFront(_ sender: Any?) {
        activationCalls += 1
        application?.keyWindow = self
    }
    func addTabbedWindow(_ window: MainWindow, ordered: NSWindow.OrderingMode) {
        precondition(ordered == .above, "Unexpected original tab-placement argument")
        let group = tabGroup ?? FixtureTabGroup([self])
        group.windows.append(window)
        for member in group.windows.compactMap({ $0 as? MainWindow }) {
            member.tabGroup = group
            member.application = application
        }
    }
}
@MainActor final class WindowController: NSObject {
    // Native NSWindow creation/registration is the declared fixture boundary.
    static var applicationForNewWindows: FixtureApplication?
    let window: FixtureWindow?
    override init() {
        let value = MainWindow()
        window = value
        super.init()
        value.windowController = self
        value.application = Self.applicationForNewWindows
        Self.applicationForNewWindows?.windows.append(value)
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    let NSApp = FixtureApplication()
    var mainWindowController: WindowController!
__CONTROLLERS__
__CACHE__
__METHODS__
    var observedLastSavedSession: WindowTabsSession? { lastSavedSession }
    var observedControllerCount: Int { windowControllers.count }
    // Explicit input boundary for "all prior windows closed"; this does not
    // execute or claim the real window notification/lifecycle path.
    func closeHostWindows() {
        mainWindowController = nil
        windowControllers.removeAll()
        NSApp.keyWindow = nil
        NSApp.windows.removeAll()
    }
    func scheduleSessionSave() { preconditionFailure("Untested lifecycle callback") }
}
@MainActor class ReusableFunc {
    static func showAlert(title: String, message: String) {
        preconditionFailure("Unexpected alert boundary")
    }
}
'''

SCENARIOS = r'''
    static func makeApp() throws -> (AppDelegate, MainWindow) {
        let value = AppDelegate()
        WindowController.applicationForNewWindows = value.NSApp
        let controller = WindowController()
        value.registerWindowController(controller)
        guard let window = controller.window as? MainWindow else {
            throw SetupError.invalid("Window fixture construction failed")
        }
        value.NSApp.keyWindow = window
        return (value, window)
    }
    static func drainOriginalActivation() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
    static func decodedSession() -> WindowTabsSession? {
        guard let data = try? Data(contentsOf: destination) else { return nil }
        return try? JSONDecoder().decode(WindowTabsSession.self, from: data)
    }
    static func seedLegacy(_ tab: TabStateSnapshot) throws -> [FileStamp] {
        try [tab.viewerState, tab.searchState, tab.authorState].enumerated().map { index, state in
            let path = directory.appendingPathComponent(filenames[index])
            try encoded(state).write(to: path)
            return try stamp(path)
        }
    }
    static func blockDestination() throws -> URL {
        try fm.createDirectory(at: destination, withIntermediateDirectories: false)
        let child = destination.appendingPathComponent("owned-write-blocker.txt")
        try Data("Disposable original migration write blocker".utf8).write(to: child)
        return child
    }
    static func verifyRestoredState(_ window: MainWindow, _ tab: TabStateSnapshot, _ label: String) {
        verifyState(window.splitVC.stateManager.getState(for: .viewer), tab.viewerState, label + " viewer")
        verifyState(window.splitVC.stateManager.getState(for: .search), tab.searchState, label + " search")
        verifyState(window.splitVC.stateManager.getState(for: .narrator), tab.authorState, label + " author")
        check(label + " original mode configuration", window.splitVC.currentMode == tab.currentMode)
        check(label + " original configure requests restore", window.setupRequests.last?.1 == true)
        check(label + " original sidebar projection", window.splitVC.sidebarItem.isCollapsed == window.splitVC.stateManager.getState(for: tab.currentMode).isSidebarCollapsed)
        check(label + " original autosave setup receiver invoked", window.splitVC.autoSaveSetupCalls == 1)
        check(label + " original display receiver invoked", window.displayCalls == 1)
    }
    static func saveAndVerifyDedup(_ value: AppDelegate, _ expected: WindowTabsSession, _ label: String) {
        value.saveAllTabsSession()
        verifySession(decodedSession(), expected, label)
        check(label + " actual save acknowledged", value.observedLastSavedSession == expected)
        if let before = try? stamp(destination) {
            recordStamp(label + ".durable", before)
            value.saveAllTabsSession()
            retained(label + " later equal state deduplicates", destination, before)
        } else {
            check(label + " later equal state deduplicates bytes retained", false)
            check(label + " later equal state deduplicates inode retained", false)
        }
    }
    static func run() async throws {
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        switch mode {
        case "blocked-migration-restore":
            let tab = snapshot(21, mode: UserDefaults.standard.lastAppMode)
            let expected = WindowTabsSession(selectedTabIndex: 0, tabs: [tab])
            let originals = try seedLegacy(tab)
            let blocker = try blockDestination()
            let blockerBefore = try stamp(blocker)
            let (value, window) = try makeApp()
            value.restorePersistedState(window)
            await drainOriginalActivation()
            verifyRestoredState(window, tab, "original failed-write restoration")
            check("unpersisted restored migration is unacknowledged", value.observedLastSavedSession == nil)
            check("failed migration created no durable session", decodedSession() == nil)
            check("original immediate and deferred activation ran", window.activationCalls == 2)
            for index in filenames.indices {
                retained("legacy mode\(index) after failed restore", directory.appendingPathComponent(filenames[index]), originals[index])
            }
            retained("original failed-restore blocker", blocker, blockerBefore)
            try fm.removeItem(at: destination)
            saveAndVerifyDedup(value, expected, "unchanged save after unblock")
        case "durable-restore":
            let tab = snapshot(51, mode: .narrator)
            let expected = WindowTabsSession(selectedTabIndex: 0, tabs: [tab])
            try require(ReaderStateManager.saveTabsSession(expected), "Durable fixture setup failed")
            let before = try stamp(destination)
            let (value, window) = try makeApp()
            value.restorePersistedState(window)
            await drainOriginalActivation()
            verifyRestoredState(window, tab, "already durable restoration")
            retained("restore itself is read-only", destination, before)
            saveAndVerifyDedup(value, expected, "ordinary save after durable restore")
            if let after = try? stamp(destination) {
                observations["firstOrdinarySaveReplacedInode"] = String(after.inode != before.inode)
                // One possible additional write is an explicit product tradeoff,
                // not a failed baseline safety assertion.
            }
        case "prior-cache-new-window":
            let tab = snapshot(81, mode: UserDefaults.standard.lastAppMode)
            let expected = WindowTabsSession(selectedTabIndex: 0, tabs: [tab])
            let (value, oldWindow) = try makeApp()
            oldWindow.splitVC.stateManager.importTabSnapshot(tab)
            oldWindow.splitVC.setupForMode(tab.currentMode)
            value.saveAllTabsSession()
            try require(decodedSession() == expected && value.observedLastSavedSession == expected,
                        "Initial original cache must reflect a real successful save")
            let previousFile = root.appendingPathComponent("previous-owned-session.json")
            try fm.moveItem(at: destination, to: previousFile)
            let previous = try stamp(previousFile)
            let originals = try seedLegacy(tab)
            let blocker = try blockDestination()
            let blockerBefore = try stamp(blocker)
            value.closeHostWindows()
            check("host close boundary preserves prior acknowledgement", value.observedLastSavedSession == expected)
            value.newWindow("fixture-new-window", restoreState: true)
            await drainOriginalActivation()
            guard let window = value.mainWindowController?.window as? MainWindow else {
                throw SetupError.invalid("Original newWindow did not retain a compatible host")
            }
            check("original newWindow selected the restoration branch", window.setupRequests.last?.1 == true)
            check("original newWindow requests original frame key", window.requestedFrameAutosaveName == "MainWindow")
            check("original controller registration is retained", value.observedControllerCount == 1)
            verifyRestoredState(window, tab, "new-window same-state restoration")
            check("restore clears even an equal prior saved cache", value.observedLastSavedSession == nil)
            check("new-window blocked migration stays non-durable", decodedSession() == nil)
            retained("previous owned durable file", previousFile, previous)
            retained("new-window blocker", blocker, blockerBefore)
            for index in filenames.indices {
                retained("new-window legacy mode\(index)", directory.appendingPathComponent(filenames[index]), originals[index])
            }
            try fm.removeItem(at: destination)
            saveAndVerifyDedup(value, expected, "same-state new-window retry")
        case "multi-tab-selection", "selection-low", "selection-high":
            let tabs = [snapshot(111, mode: .viewer), snapshot(141, mode: .search), snapshot(171, mode: .narrator)]
            let selected = mode == "selection-low" ? -8 : mode == "selection-high" ? 999 : 1
            let source = WindowTabsSession(selectedTabIndex: selected, tabs: tabs)
            try require(ReaderStateManager.saveTabsSession(source), "Durable multitab fixture setup failed")
            let expectedIndex = min(max(0, selected), tabs.count - 1)
            let expected = WindowTabsSession(selectedTabIndex: expectedIndex, tabs: tabs)
            let (value, first) = try makeApp()
            value.restorePersistedState(first)
            await drainOriginalActivation()
            let restored = first.tabGroup?.windows.compactMap { $0 as? MainWindow } ?? [first]
            check("original restoration creates all host controllers", value.observedControllerCount == tabs.count)
            check("original restoration retains ordered host group", restored.count == tabs.count)
            if restored.count == tabs.count {
                for index in tabs.indices { verifyRestoredState(restored[index], tabs[index], "restored tab\(index)") }
                check("original selected index clamp chooses expected host", value.NSApp.keyWindow === restored[expectedIndex])
                check("original activation updates selected group host", first.tabGroup?.selectedWindow === restored[expectedIndex])
                check("selected host immediate and deferred activation ran", restored[expectedIndex].activationCalls == 2)
            }
            saveAndVerifyDedup(value, expected, "original restored multitab save")
        case "absent-session-and-nil-window":
            let (value, window) = try makeApp()
            value.restorePersistedState(nil)
            await drainOriginalActivation()
            check("nil-window restore leaves receiver untouched", window.setupRequests.isEmpty && window.displayCalls == 0)
            check("nil-window restore does not create acknowledgement", value.observedLastSavedSession == nil)
            value.restorePersistedState(window)
            await drainOriginalActivation()
            check("absent session uses original empty-content fallback", window.setupRequests.count == 1 && window.setupRequests.last?.1 == false)
            check("absent session requests original display receiver", window.displayCalls == 1)
            check("absent session does not activate restored window", window.activationCalls == 0)
            check("absent session remains unacknowledged", value.observedLastSavedSession == nil)
            check("absent session creates no durable file", !fm.fileExists(atPath: destination.path))
        default: throw SetupError.invalid("Unknown case: \(mode)")
        }
    }
    static func main() async {
        var setupError: String?
        do { try await run() } catch { setupError = String(describing: error) }
        let value = Evidence(mode: mode, checks: checks, observations: observations, setupError: setupError)
        do { try encoded(value).write(to: URL(fileURLWithPath: CommandLine.arguments[3])) }
        catch { print("Evidence write failed: \(error)"); exit(2) }
        let failed = checks.filter { !$0.passed }.count
        print("\(mode): \(checks.count - failed) passed, \(failed) failed, setupError=\(setupError ?? "none")")
        exit(failed == 0 && setupError == nil ? 0 : 1)
    }
'''

CASES = ["blocked-migration-restore", "durable-restore", "prior-cache-new-window",
         "multi-tab-selection", "selection-low", "selection-high", "absent-session-and-nil-window"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path, required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        raise SystemExit("Original AppKit model/codecs require macOS")
    args.output.mkdir(parents=True, exist_ok=False)
    (args.output / "session_restore_retry_controls.py").write_bytes(pathlib.Path(__file__).read_bytes())
    (args.output / "reader_session_migration_controls.py").write_bytes(pathlib.Path(shared.__file__).read_bytes())
    original = (args.repo / shared.MANAGER).read_bytes()
    manager = original.decode()
    assert manager.count(shared.LOOKUP) == 1 and shared.ISOLATED_LOOKUP not in manager
    isolated = manager.replace(shared.LOOKUP, shared.ISOLATED_LOOKUP)
    assert isolated.replace(shared.ISOLATED_LOOKUP, shared.LOOKUP).encode() == original
    app = (args.repo / APP).read_text()
    methods = {marker: shared.declaration(app, marker) for marker in METHODS}
    assert app.count(CACHE) == 1 and app.count(CONTROLLERS) == 1
    hosts = HOSTS.replace("__CACHE__", CACHE).replace("__CONTROLLERS__", CONTROLLERS).replace("__METHODS__", "\n\n".join(methods.values()))
    helpers = shared.DRIVER[shared.DRIVER.index("    static let fm ="):shared.DRIVER.index("    static func seedLegacy")]
    driver = (shared.DRIVER[:shared.DRIVER.index("@main")] +
              "@main @MainActor\nstruct SessionRestoreRetryControls {\n" + helpers + SCENARIOS + "\n}\n")
    compiled = []
    for source in shared.SOURCES:
        path = args.output / "original-source" / source
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(isolated.encode() if source == shared.MANAGER else (args.repo / source).read_bytes())
        compiled.append(path)
    original_app = args.output / "original-source" / APP
    original_app.parent.mkdir(parents=True, exist_ok=True)
    original_app.write_text(app)
    defaults = (args.repo / shared.DEFAULTS).read_text()
    key = 'private let key = "LastAppMode"'
    assert defaults.count(key) == 1
    markers = ["    var lastAppMode: AppMode {", "    var textViewFontName: String {", "    enum TextViewKeys {"]
    declarations = {marker: shared.declaration(defaults, marker) for marker in markers}
    defaults_copy = "import Foundation\n" + key + "\nextension UserDefaults {\n" + "\n\n".join(declarations.values()) + "\n}\n"
    for name, text in [("OriginalDefaultsDeclarations.swift", defaults_copy), ("OriginalRestoreMethodsWithHostBoundaries.swift", hosts),
                       ("SessionRestoreRetryControls.swift", driver)]:
        path = args.output / name
        path.write_text(text)
        compiled.append(path)
    executable = args.output / "session-restore-retry-controls"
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
        "original_methods_sha256": {marker: shared.digest(value.encode()) for marker, value in methods.items()},
        "defaults_declarations_sha256": {name: shared.digest(value.encode()) for name, value in declarations.items()},
        "boundary": "Seven verbatim AppDelegate methods: restore/save/configure/register/keyWindow/activate/newWindow; original cache/controller-set declarations. Deterministic reference window/app/SplitVC/window-construction receivers and explicit prior-windows-closed input, not real NSWindow/UI. Original immediate and main-queue deferred activation bodies execute and drain. Original21-file manager/model/codec closure; sole reversible ApplicationSupport-root substitution; original defaults declarations/key. No persistence/model/filesystem/codec doubles. Uninvoked lifecycle/alert shells fail fast. No actual timer, window-server, OS lifecycle, rendered UI or full-App acceptance.",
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
