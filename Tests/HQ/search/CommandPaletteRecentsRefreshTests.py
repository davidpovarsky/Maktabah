#!/usr/bin/env python3
"""Run the original CommandPalette view in retained, non-foreground Apple hosts.

The nine original package sources are compiled without dependency substitutes.
A single passive NSViewRepresentable background is inserted into the test copy
of CommandPaletteView. Removing that exact insertion recovers the input bytes.
The probe records values; it never mutates the view, its State, or its store.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import plistlib
import shutil
import subprocess
import sys
import time

PACKAGE = "Source/ChavrusaText/Dependencies/CommandPalette/Sources/CommandPalette"
PRODUCT = PACKAGE + "/Views/CommandPaletteView.swift"
ORIGINALS = [
    "Model/Command.swift",
    "Model/CommandShortcut.swift",
    "Recents/RecentCommands.swift",
    "Search/CommandPaletteResults.swift",
    "Search/CommandPaletteSelection.swift",
    "Search/FuzzyMatcher.swift",
    "Views/CommandPaletteModifier.swift",
    "Views/CommandPaletteView.swift",
    "Views/PaletteComponents.swift",
]
MARKER = "        .frame(maxWidth: 640)\n"
PASSIVE_PROBE = (
    "        .background(PaletteRecentsSnapshotView(key: placeholder, rows: selection.rows,\n"
    "            selectedRowID: selection.selectedRowID, query: query))\n"
)

SWIFT = r'''
import AppKit
import Combine
import Foundation
import SwiftUI

struct PaletteSnapshot: Codable, Equatable {
    let rowIDs: [String]
    let commandIDs: [String]
    let selectedRowID: String?
    let query: String
    let nativeProbeIdentity: String
}
struct PaletteTrace: Codable {
    let key: String
    let snapshot: PaletteSnapshot
}
@MainActor
enum PaletteProbeSink {
    static var latest: [String: PaletteSnapshot] = [:]
    static var creations: [String: Int] = [:]
    static var updates: [String: Int] = [:]
    static var traces: [PaletteTrace] = []

    static func capture(key: String, rows: [CommandPaletteRow], selectedRowID: String?,
                        query: String, view: NSView) {
        let value = PaletteSnapshot(rowIDs: rows.map(\.id),
                                    commandIDs: rows.compactMap { $0.item?.command.id },
                                    selectedRowID: selectedRowID, query: query,
                                    nativeProbeIdentity: String(describing: ObjectIdentifier(view)))
        updates[key, default: 0] += 1
        if latest[key] != value {
            traces.append(PaletteTrace(key: key, snapshot: value))
        }
        latest[key] = value
    }
}

/// Passive test-only receiver. It does not receive bindings or a RecentCommandsStore.
@MainActor
struct PaletteRecentsSnapshotView: NSViewRepresentable {
    let key: String
    let rows: [CommandPaletteRow]
    let selectedRowID: String?
    let query: String

    func makeNSView(context: Context) -> NSView {
        PaletteProbeSink.creations[key, default: 0] += 1
        return NSView(frame: .zero)
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        PaletteProbeSink.capture(key: key, rows: rows, selectedRowID: selectedRowID,
                                 query: query, view: nsView)
    }
}

@MainActor
final class PaletteFixtureCounters {
    var actions = 0
    var dismissals = 0
}
@MainActor
final class PaletteFixtureInputs: ObservableObject {
    @Published var commands: [Command]
    @Published var query: String
    let recents: RecentCommandsStore
    init(commands: [Command], query: String = "", recents: RecentCommandsStore) {
        self.commands = commands
        self.query = query
        self.recents = recents
    }
}
@MainActor
struct PaletteFixtureRoot: View {
    @ObservedObject var inputs: PaletteFixtureInputs
    let key: String
    let initialSelection: String?
    let counters: PaletteFixtureCounters

    var body: some View {
        CommandPaletteView(commands: inputs.commands, recents: inputs.recents,
                           placeholder: key, initialQuery: inputs.query,
                           initialSelection: initialSelection, autofocus: false,
                           drawsSurface: false, queryBinding: $inputs.query,
                           onDismiss: { counters.dismissals += 1 })
    }
}
@MainActor
final class PaletteFixtureHost {
    let key: String
    let inputs: PaletteFixtureInputs
    let hosting: NSHostingView<PaletteFixtureRoot>
    let window: NSWindow
    let originalHostingIdentity: String

    init(key: String, inputs: PaletteFixtureInputs, initialSelection: String?,
         counters: PaletteFixtureCounters) {
        self.key = key
        self.inputs = inputs
        let root = PaletteFixtureRoot(inputs: inputs, key: key,
                                      initialSelection: initialSelection, counters: counters)
        hosting = NSHostingView(rootView: root)
        hosting.frame = NSRect(x: 0, y: 0, width: 560, height: 460)
        originalHostingIdentity = String(describing: ObjectIdentifier(hosting))
        window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless],
                          backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        // Never order front, make key, activate, send HID, or replace rootView.
        window.orderOut(nil)
    }
    func layout() {
        hosting.needsLayout = true
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()
    }
    func retire() {
        window.contentView = nil
        window.close()
    }
}
struct PaletteCheck: Codable {
    let name: String
    let actual: String
    let expected: String
    let passed: Bool
}
struct PaletteSummary: Codable {
    let passed: Int
    let failed: Int
    let total: Int
}
struct PaletteNativeState: Codable {
    let stage: String
    let activationPolicy: Int
    let applicationActive: Bool
    let windowCount: Int
    let visibleWindowCount: Int
    let hasKeyWindow: Bool
    let hasMainWindow: Bool
}
struct PaletteReport: Codable {
    let summary: PaletteSummary
    let setupErrors: [String]
    let checks: [PaletteCheck]
    let snapshots: [String: PaletteSnapshot]
    let probeCreations: [String: Int]
    let probeUpdates: [String: Int]
    let traces: [PaletteTrace]
    let storeWitnesses: [String: [String]]
    let hostIdentities: [String: String]
    let nativeStates: [PaletteNativeState]
    let policySetResult: Bool?
    let bundlePath: String
    let launchInfo: [String: String]
    let boundary: String
}
@MainActor
@main
struct PaletteRecentsControls {
    static var checks: [PaletteCheck] = []
    static var setupErrors: [String] = []
    static var witnesses: [String: [String]] = [:]
    static var hosts: [PaletteFixtureHost] = []
    static var nativeStates: [PaletteNativeState] = []
    static var policySetResult: Bool?

    static func observeNative(_ stage: String) {
        let application = NSApplication.shared
        nativeStates.append(PaletteNativeState(stage: stage,
            activationPolicy: application.activationPolicy().rawValue,
            applicationActive: application.isActive, windowCount: application.windows.count,
            visibleWindowCount: application.windows.filter(\.isVisible).count,
            hasKeyWindow: application.keyWindow != nil, hasMainWindow: application.mainWindow != nil))
    }

    static func encoded<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(data: try! encoder.encode(value), encoding: .utf8)!
    }
    static func expect<T: Encodable & Equatable>(_ name: String, _ actual: T, _ expected: T) {
        checks.append(PaletteCheck(name: name, actual: encoded(actual),
                                   expected: encoded(expected), passed: actual == expected))
    }
    static func pump(_ duration: TimeInterval = 0.18) {
        let deadline = Date().addingTimeInterval(duration)
        repeat {
            for host in hosts { host.layout() }
            _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        } while Date() < deadline
        observeNative("after-pump-\(nativeStates.count)")
        let application = NSApplication.shared
        if application.isActive || application.keyWindow != nil || application.mainWindow != nil ||
            application.windows.contains(where: \.isVisible) {
            setupErrors.append("Retained-host pump violated the non-foreground fixture boundary.")
            emit(exitCode: 2)
        }
    }
    static func snapshot(_ key: String) -> PaletteSnapshot? {
        PaletteProbeSink.latest[key]
    }
    static func rows(_ key: String) -> [String] {
        snapshot(key)?.rowIDs ?? ["MISSING_NATIVE_PROBE"]
    }
    static func selected(_ key: String) -> String? {
        snapshot(key)?.selectedRowID
    }
    static func witness(_ key: String, _ store: RecentCommandsStore) {
        witnesses[key] = store.ids
    }
    static func pairRows(_ prefix: String, _ expected: [String]) {
        expect(prefix + ".first.rows", rows("first"), expected)
        expect(prefix + ".second.rows", rows("second"), expected)
    }
    static func emit(exitCode: Int32) -> Never {
        let hostIdentities = Dictionary(uniqueKeysWithValues: hosts.map {
            ($0.key, $0.originalHostingIdentity)
        })
        observeNative("before-retire")
        for host in hosts { host.retire() }
        hosts.removeAll()
        observeNative("after-retire")
        let report = PaletteReport(
            summary: PaletteSummary(passed: checks.filter(\.passed).count,
                                    failed: checks.filter { !$0.passed }.count,
                                    total: checks.count),
            setupErrors: setupErrors, checks: checks,
            snapshots: PaletteProbeSink.latest, probeCreations: PaletteProbeSink.creations,
            probeUpdates: PaletteProbeSink.updates, traces: PaletteProbeSink.traces,
            storeWitnesses: witnesses,
            hostIdentities: hostIdentities, nativeStates: nativeStates,
            policySetResult: policySetResult, bundlePath: Bundle.main.bundlePath,
            launchInfo: ["LSUIElement": String(describing: Bundle.main.object(forInfoDictionaryKey: "LSUIElement")),
                         "LSBackgroundOnly": String(describing: Bundle.main.object(forInfoDictionaryKey: "LSBackgroundOnly"))],
            boundary: "Original whole SwiftUI package in non-foreground retained NSHostingViews; original in-memory recents; one passive snapshot receiver. No App/iPad lifecycle/HID/visual/focus/persistence acceptance."
        )
        print(encoded(report))
        exit(exitCode)
    }

    static func main() {
        let application = NSApplication.shared
        observeNative("before-policy")
        policySetResult = application.setActivationPolicy(.accessory)
        observeNative("after-policy")
        guard application.activationPolicy() == .accessory,
              !application.isActive, application.windows.isEmpty,
              application.keyWindow == nil, application.mainWindow == nil else {
            setupErrors.append("Accessory policy or initial non-foreground state was not established.")
            emit(exitCode: 2)
        }
        let counters = PaletteFixtureCounters()
        let commands = [
            Command("Alpha", id: "a", section: "Books") { counters.actions += 1 },
            Command("Beta", id: "b", section: "Books") { counters.actions += 1 },
            Command("Gamma", id: "c", section: "Books") { counters.actions += 1 },
        ]
        let memory = InMemoryRecentCommandsStorage(["a"])
        let store = RecentCommandsStore(storage: memory, limit: 3)
        let first = PaletteFixtureInputs(commands: commands, recents: store)
        let second = PaletteFixtureInputs(commands: commands, recents: store)
        let filtered = PaletteFixtureInputs(commands: commands, query: "be", recents: store)
        let empty = PaletteFixtureInputs(commands: [], recents: store)
        let qualifierMemory = InMemoryRecentCommandsStorage()
        let qualifierStore = RecentCommandsStore(storage: qualifierMemory)
        let qualifier = PaletteFixtureInputs(commands: commands, recents: qualifierStore)
        hosts = [
            PaletteFixtureHost(key: "first", inputs: first, initialSelection: "b", counters: counters),
            PaletteFixtureHost(key: "second", inputs: second, initialSelection: "a", counters: counters),
            PaletteFixtureHost(key: "filtered", inputs: filtered, initialSelection: "b", counters: counters),
            PaletteFixtureHost(key: "empty", inputs: empty, initialSelection: nil, counters: counters),
            PaletteFixtureHost(key: "qualifier", inputs: qualifier, initialSelection: nil, counters: counters),
        ]
        observeNative("after-host-creation")
        let books = ["header:section:Books", "section:Books/a", "section:Books/b", "section:Books/c"]
        let onlyBeta = ["header:section:Books", "section:Books/b"]
        let initialRows = ["header:recent", "recent/a"] + books
        pump(0.4)
        guard rows("first") == initialRows, rows("second") == initialRows,
              rows("filtered") == onlyBeta, rows("empty") == [],
              selected("first") == "section:Books/b", selected("second") == "recent/a",
              hosts.allSatisfy({ !$0.window.isVisible && !$0.window.isKeyWindow && !$0.window.isMainWindow }),
              hosts.allSatisfy({ PaletteProbeSink.creations[$0.key] == 1 }) else {
            setupErrors.append("Initial whole-view/native-probe qualification failed.")
            emit(exitCode: 2)
        }
        // Positive qualification exercises the actual original SwiftUI observers.
        // No fixture code directly changes query State, selection State, or rows.
        qualifier.query = "be"
        pump()
        guard rows("qualifier") == onlyBeta, snapshot("qualifier")?.query == "be" else {
            setupErrors.append("Original query-binding/query observer did not execute in retained host.")
            emit(exitCode: 2)
        }
        qualifier.query = ""
        pump()
        var qualificationCommands = commands
        qualificationCommands.append(Command("Delta", id: "d", section: "Books") { counters.actions += 1 })
        qualifier.commands = qualificationCommands
        pump()
        guard rows("qualifier") == books + ["section:Books/d"] else {
            setupErrors.append("Original commands observer did not execute in retained host.")
            emit(exitCode: 2)
        }
        expect("qualification.query-observer", snapshot("qualifier")?.query, Optional(""))
        expect("qualification.commands-observer", rows("qualifier"), books + ["section:Books/d"])
        expect("qualification.first-original-selection", selected("first"), Optional("section:Books/b"))
        expect("qualification.second-original-selection", selected("second"), Optional("recent/a"))
        let identities = Dictionary(uniqueKeysWithValues: hosts.map {
            ($0.key, snapshot($0.key)!.nativeProbeIdentity)
        })
        pairRows("initial", initialRows)
        expect("initial.filtered", rows("filtered"), onlyBeta)
        expect("initial.empty", rows("empty"), [])
        witness("initial", store)

        store.record(commands[1])
        pump()
        witness("record-b", store)
        expect("record-b.actual-store", store.ids, ["b", "a"])
        pairRows("record-b", ["header:recent", "recent/b", "recent/a"] + books)
        expect("record-b.first-selection-kept", selected("first"), Optional("section:Books/b"))
        expect("record-b.second-selection-kept", selected("second"), Optional("recent/a"))
        expect("record-b.filtered-unchanged", rows("filtered"), onlyBeta)
        expect("record-b.empty-unchanged", rows("empty"), [])

        store.record(id: "c")
        pump()
        witness("record-c", store)
        expect("record-c.actual-store", store.ids, ["c", "b", "a"])
        pairRows("record-c", ["header:recent", "recent/c", "recent/b", "recent/a"] + books)
        expect("record-c.first-selection-kept", selected("first"), Optional("section:Books/b"))
        expect("record-c.second-selection-kept", selected("second"), Optional("recent/a"))

        store.record(id: "b")
        pump()
        witness("reorder-b", store)
        expect("reorder-b.actual-store", store.ids, ["b", "c", "a"])
        pairRows("reorder-b", ["header:recent", "recent/b", "recent/c", "recent/a"] + books)
        expect("reorder-b.first-selection-kept", selected("first"), Optional("section:Books/b"))
        expect("reorder-b.second-selection-kept", selected("second"), Optional("recent/a"))

        let beforeDuplicate = store.ids
        let savesBeforeDuplicate = memory.saveCount
        store.record(id: "b")
        pump()
        witness("duplicate-b", store)
        expect("duplicate-b.same-original-ids", store.ids, beforeDuplicate)
        expect("duplicate-b.original-save-ran-once", memory.saveCount, savesBeforeDuplicate + 1)
        pairRows("duplicate-b", ["header:recent", "recent/b", "recent/c", "recent/a"] + books)

        store.remove(id: "a")
        pump()
        witness("remove-a", store)
        expect("remove-a.actual-store", store.ids, ["b", "c"])
        pairRows("remove-a", ["header:recent", "recent/b", "recent/c"] + books)
        expect("remove-a.first-selection-kept", selected("first"), Optional("section:Books/b"))
        expect("remove-a.removed-recent-row-falls-back", selected("second"), Optional("recent/b"))

        store.record(id: "unknown")
        pump()
        witness("unknown", store)
        expect("unknown.actual-store", store.ids, ["unknown", "b", "c"])
        pairRows("unknown", ["header:recent", "recent/b", "recent/c"] + books)
        expect("unknown.not-rendered", snapshot("first")?.commandIDs.contains("unknown"), Optional(false))
        expect("unknown.filtered-unchanged", rows("filtered"), onlyBeta)
        expect("unknown.empty-unchanged", rows("empty"), [])

        store.clear()
        pump()
        witness("clear", store)
        expect("clear.actual-store", store.ids, [])
        pairRows("clear", books)
        expect("clear.first-selection-kept", selected("first"), Optional("section:Books/b"))
        expect("clear.removed-recent-falls-back", selected("second"), Optional("section:Books/a"))
        expect("clear.filtered-unchanged", rows("filtered"), onlyBeta)
        expect("clear.empty-unchanged", rows("empty"), [])

        store.record(id: "unknown")
        pump()
        witness("unknown-only", store)
        expect("unknown-only.actual-store", store.ids, ["unknown"])
        pairRows("unknown-only", books)
        expect("unknown-only.no-recent-header", rows("first").contains("header:recent"), false)

        store.record(id: "a")
        pump()
        witness("repopulate-a", store)
        expect("repopulate-a.actual-store", store.ids, ["a", "unknown"])
        pairRows("repopulate-a", initialRows)
        expect("repopulate-a.first-selection-kept", selected("first"), Optional("section:Books/b"))
        expect("repopulate-a.existing-category-row-kept", selected("second"), Optional("section:Books/a"))
        expect("repopulate-a.filtered-unchanged", rows("filtered"), onlyBeta)
        expect("repopulate-a.empty-unchanged", rows("empty"), [])

        for host in hosts {
            expect("retained." + host.key + ".hosting-identity",
                   String(describing: ObjectIdentifier(host.hosting)), host.originalHostingIdentity)
            expect("retained." + host.key + ".probe-identity",
                   snapshot(host.key)?.nativeProbeIdentity, identities[host.key])
            expect("retained." + host.key + ".single-probe", PaletteProbeSink.creations[host.key], Optional(1))
            expect("retained." + host.key + ".not-visible", host.window.isVisible, false)
            expect("retained." + host.key + ".not-key", host.window.isKeyWindow, false)
        }
        expect("callbacks.no-unsolicited-dismissal", counters.dismissals, 0)
        expect("callbacks.no-unsolicited-action", counters.actions, 0)
        expect("memory.only-original-writes", memory.saveCount, 9)
        expect("qualification.memory-untouched", qualifierMemory.saveCount, 0)
        expect("native.no-key-window", application.keyWindow == nil, true)
        expect("native.no-main-window", application.mainWindow == nil, true)
        expect("native.application-not-active", application.isActive, false)
        expect("native.activation-remains-accessory", application.activationPolicy().rawValue,
               NSApplication.ActivationPolicy.accessory.rawValue)
        observeNative("after-controls")
        let failed = checks.filter { !$0.passed }.count
        emit(exitCode: failed == 0 ? 0 : 1)
    }
}
'''

def digest(data):
    return hashlib.sha256(data).hexdigest()

def file_record(path, logical=None):
    raw = path.read_bytes()
    return {
        "path": logical or str(path),
        "bytes": len(raw),
        "sha256": digest(raw),
        "blob": hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest(),
    }

def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-root", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    root = args.source_root.resolve()
    out = args.out.resolve()
    if platform.system() != "Darwin":
        raise SystemExit("This control requires the real Apple SwiftUI/AppKit runtime.")
    if out.exists():
        raise SystemExit("Refusing to replace an existing phase: " + str(out))
    out.mkdir(parents=True)
    source_dir = out / "inputs"
    derived_dir = out / "derived"
    source_dir.mkdir()
    derived_dir.mkdir()
    input_rows = []
    original_bytes = {}
    for rel in ORIGINALS:
        p = root / PACKAGE / rel
        raw = p.read_bytes()
        original_bytes[rel] = raw
        destination = source_dir / rel
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(raw)
        input_rows.append(file_record(destination, PACKAGE + "/" + rel))
    runner = Path(__file__).resolve()
    runner_copy = source_dir / "CommandPaletteRecentsRefreshTests.py"
    runner_copy.write_bytes(runner.read_bytes())
    input_rows.append(file_record(runner_copy, "Tests/HQ/search/CommandPaletteRecentsRefreshTests.py"))
    original = original_bytes["Views/CommandPaletteView.swift"].decode()
    if original.count(MARKER) != 1 or PASSIVE_PROBE in original:
        raise SystemExit("Original-body passive-probe insertion point is not exact.")
    instrumented = original.replace(MARKER, PASSIVE_PROBE + MARKER, 1)
    assert instrumented.replace(PASSIVE_PROBE, "", 1) == original
    derived_view = derived_dir / "CommandPaletteView.swift"
    derived_view.write_text(instrumented)
    probe = derived_dir / "PaletteRecentsProbe.swift"
    probe.write_text(SWIFT)
    inputs = {
        "originalFiles": input_rows,
        "derivedFiles": [file_record(derived_view), file_record(probe)],
        "probeInsertion": PASSIVE_PROBE,
        "inverseExact": True,
        "originalSwiftFiles": len(ORIGINALS),
        "boundaries": [
            "One passive NSViewRepresentable background in the otherwise complete original view.",
            "The probe receives values, never a Binding or RecentCommandsStore.",
            "Complete original model/store/results/selection/matcher/components/modifier code.",
            "Original InMemoryRecentCommandsStorage; no shared preferences or persistence.",
            "Actual retained NSHostingView managed State and observation; no root replacement.",
            "Non-foreground fixture windows only; no HID/App/iPad lifecycle/visual/focus acceptance.",
        ],
        "python": {"executable": sys.executable, "version": sys.version},
    }
    write_json(out / "INPUTS.json", inputs)
    commands = []
    def run(name, argv, timeout=180):
        start = time.time()
        with (out / (name + ".stdout")).open("wb") as stdout, (out / (name + ".stderr")).open("wb") as stderr:
            try:
                result = subprocess.run(argv, stdout=stdout, stderr=stderr, timeout=timeout)
                code = result.returncode
            except subprocess.TimeoutExpired:
                code = 124
        commands.append({"name": name, "argv": list(map(str, argv)), "exit": code,
                         "startedUnix": start, "durationSeconds": time.time() - start})
        write_json(out / "COMMANDS.json", commands)
        return code
    result = {"schema": "otzaria.palette-recents-controls/1", "inputManifestSHA256": digest((out / "INPUTS.json").read_bytes()),
              "setupErrors": [], "compileExit": None, "runtimeExit": None, "summary": None}
    try:
        swift_path = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
        sdk = subprocess.check_output(["xcrun", "--show-sdk-path"], text=True).strip()
        version_code = run("swift-version", [swift_path, "--version"], 30)
        toolchain = {
            "swiftc": swift_path, "swiftcSHA256": digest(Path(swift_path).read_bytes()),
            "sdk": sdk, "uname": platform.uname()._asdict(),
            "swVers": subprocess.check_output(["sw_vers"], text=True),
            "xcode": subprocess.check_output(["xcodebuild", "-version"], text=True),
            "versionExit": version_code,
        }
        write_json(out / "TOOLCHAIN.json", toolchain)
        if version_code:
            raise RuntimeError("Compiler version command failed.")
        compiled = [
            derived_view if rel == "Views/CommandPaletteView.swift" else source_dir / rel
            for rel in ORIGINALS
        ] + [probe]
        bundle = out / "PaletteRecentsProbe.app"
        executables = bundle / "Contents" / "MacOS"
        executables.mkdir(parents=True)
        (bundle / "Contents" / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": "org.otzaria.component.palette-recents",
            "CFBundleName": "PaletteRecentsProbe", "CFBundleExecutable": "PaletteRecentsProbe",
            "CFBundlePackageType": "APPL", "LSUIElement": True, "LSBackgroundOnly": False,
        }))
        executable = executables / "PaletteRecentsProbe"
        argv = [swift_path, "-swift-version", "6", "-parse-as-library", "-j", "1",
                "-sdk", sdk, "-target", "arm64-apple-macos14.0",
                "-module-cache-path", str(out / "module-cache"),
                "-Xcc", "-fmodules-cache-path=" + str(out / "clang-cache")]
        argv += list(map(str, compiled)) + ["-o", str(executable)]
        result["compileExit"] = run("compile", argv)
        if result["compileExit"]:
            raise RuntimeError("Original-package component compilation failed.")
        result["runtimeExit"] = run("runtime", [str(executable)], 40)
        try:
            cases = json.loads((out / "runtime.stdout").read_text())
        except (ValueError, OSError) as error:
            raise RuntimeError("Runtime did not emit a complete JSON report: " + str(error))
        write_json(out / "CASES.json", cases)
        result["summary"] = cases.get("summary")
        result["setupErrors"].extend(cases.get("setupErrors", []))
        expected_runtime = 2 if result["setupErrors"] else (1 if cases["summary"]["failed"] else 0)
        if result["runtimeExit"] != expected_runtime:
            raise RuntimeError("Runtime exit does not match its authentic check report.")
    except Exception as error:
        result["setupErrors"].append(type(error).__name__ + ": " + str(error))
    result["inputsUnchanged"] = all((root / PACKAGE / rel).read_bytes() == raw for rel, raw in original_bytes.items())
    result["runnerUnchanged"] = runner.read_bytes() == runner_copy.read_bytes()
    result["diagnostics"] = {
        name: {"bytes": (out / name).stat().st_size, "sha256": digest((out / name).read_bytes())}
        for name in ["compile.stderr", "runtime.stderr"] if (out / name).exists()
    }
    result["commands"] = commands
    code = 2 if result["setupErrors"] or not result["inputsUnchanged"] or not result["runnerUnchanged"] else result["runtimeExit"]
    result["runnerExit"] = code
    write_json(out / "RESULT.json", result)
    print(json.dumps({"out": str(out), "compileExit": result["compileExit"], "runtimeExit": result["runtimeExit"],
                      "summary": result["summary"], "setupErrors": result["setupErrors"], "runnerExit": code}))
    return code

if __name__ == "__main__":
    raise SystemExit(main())

