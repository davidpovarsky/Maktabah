#!/usr/bin/env python3
"""Exercise the complete original Navigation controller and compiled original nib.

The only source adaptation appends two read-only accessors for the original
private DispatchWorkItem references. The reader is a declared stored-property
and jump-request receiver; it implements no database, page loading or debounce.
Real NSSlider.sendAction, NSTextField, DispatchWorkItem and the main queue run.
No window is created, shown or activated, and no App/native campaign is run.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import plistlib
import subprocess
import time
import xml.etree.ElementTree as ET

PRODUCT = "Source/Features/Reader/macOS/Navigation.swift"
NIB = "Source/UI/macOS/XIB/Base.lproj/Navigation.xib"
REFERENCES = [
    "Source/Features/Reader/macOS/IbarotTextVC.swift",
    "Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift",
]

INSPECTION = r'''
// Test-only read access. No task is created, cancelled, scheduled or replaced.
extension Navigation {
    func fixturePageWorkItem() -> DispatchWorkItem? { workItem }
    func fixturePartWorkItem() -> DispatchWorkItem? { juzWorkItem }
}
'''

BOUNDARY = r'''
import Cocoa

// Explicit receiver boundary: original Navigation reads these values and
// calls these endpoints. It is not the real reader/database implementation.
@MainActor final class ReaderViewModel {
    var totalParts = 8
    var currentPart: Int? = 3
    var minPageInPart = 1
    var maxPageInPart = 100
    var currentPage: Int? = 40
    var onNavigationLimitsChanged: (() -> Void)?
    var updateCalls = 0
    var requests: [String] = []
    func updateNavigationLimits() {
        updateCalls += 1
        onNavigationLimitsChanged?()
    }
    func jumpToPage(_ page: Int) { requests.append("page:\(page)") }
    func jumpToPart(_ part: Int) { requests.append("part:\(part)") }
}
'''

DRIVER = r'''
import Cocoa

struct Row: Codable {
    let group: String
    let name: String
    let actual: String
    let expected: String
    let passed: Bool
}
struct Setup: Codable {
    let group: String
    let values: [String: Bool]
}
struct ApplicationState: Codable {
    let active: Bool
    let visibleWindows: Int
    let keyWindow: Bool
    let mainWindow: Bool
    let activationPolicy: Int
}
struct Evidence: Codable {
    let checks: [Row]
    let setups: [Setup]
    let setupErrors: [String]
    let applicationBefore: ApplicationState
    let applicationAfter: ApplicationState
    let bundleIdentifier: String?
    let bundlePath: String
}

@MainActor enum Controls {
    static var rows: [Row] = []
    static var setups: [Setup] = []
    static var errors: [String] = []

    enum Axis: String, CaseIterable {
        case page, part
        var current: Int { self == .page ? 40 : 3 }
        var first: Int { self == .page ? 45 : 5 }
        var latest: Int { self == .page ? 49 : 6 }
        var oppositeCurrent: String { self == .page ? "3" : "40" }
        @MainActor func slider(_ c: Navigation) -> NSSlider { self == .page ? c.pageSlider : c.juzSlider }
        @MainActor func label(_ c: Navigation) -> NSTextField { self == .page ? c.pageCurrent : c.juzCurrent }
        @MainActor func oppositeLabel(_ c: Navigation) -> NSTextField { self == .page ? c.juzCurrent : c.pageCurrent }
        @MainActor func item(_ c: Navigation) -> DispatchWorkItem? {
            self == .page ? c.fixturePageWorkItem() : c.fixturePartWorkItem()
        }
        @MainActor func oppositeItem(_ c: Navigation) -> DispatchWorkItem? {
            self == .page ? c.fixturePartWorkItem() : c.fixturePageWorkItem()
        }
        func request(_ value: Int) -> String { "\(rawValue):\(value)" }
        @MainActor func send(_ value: Int, _ c: Navigation) {
            let control = slider(c)
            control.integerValue = value
            if !control.sendAction(control.action, to: control.target) {
                errors.append("\(rawValue) original nib action did not dispatch")
            }
        }
    }

    static func state() -> ApplicationState {
        ApplicationState(active: NSApp.isActive,
            visibleWindows: NSApp.windows.filter(\.isVisible).count,
            keyWindow: NSApp.keyWindow != nil, mainWindow: NSApp.mainWindow != nil,
            activationPolicy: NSApp.activationPolicy().rawValue)
    }
    static func isUnpresented() -> Bool {
        !NSApp.isActive && NSApp.keyWindow == nil && NSApp.mainWindow == nil
            && !NSApp.windows.contains(where: \.isVisible)
    }
    static func drain(_ seconds: TimeInterval = 0.34) {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            _ = RunLoop.main.run(mode: .default,
                before: min(deadline, Date().addingTimeInterval(0.01)))
        }
    }
    static func check(_ group: String, _ name: String, _ actual: String, _ expected: String) {
        rows.append(Row(group: group, name: name, actual: actual,
            expected: expected, passed: actual == expected))
    }
    static func check(_ group: String, _ name: String, _ actual: Bool, _ expected: Bool) {
        check(group, name, String(actual), String(expected))
    }
    static func trace(_ model: ReaderViewModel) -> String { model.requests.joined(separator: ",") }

    static func prepare(_ group: String) -> (Navigation, ReaderViewModel)? {
        let model = ReaderViewModel()
        let controller = Navigation(nibName: "Navigation", bundle: .main)
        controller.viewModel = model
        _ = controller.view
        controller.viewDidAppear()
        drain(0.03)
        let outlets = controller.juzCurrent != nil && controller.juzMax != nil
            && controller.juzSlider != nil && controller.juzTextVStack != nil
            && controller.juzSliderVStack != nil && controller.hLine != nil
            && controller.rootStackView != nil && controller.pageCurrent != nil
            && controller.pageMax != nil && controller.pageSlider != nil && controller.xBtn != nil
        guard outlets else {
            setups.append(Setup(group: group, values: ["all original outlets": false]))
            errors.append(group + ": original nib outlet load failed")
            return nil
        }
        let values: [String: Bool] = [
            "all original outlets": outlets,
            "original page target": controller.pageSlider.target === controller,
            "original part target": controller.juzSlider.target === controller,
            "original page action": controller.pageSlider.action == #selector(Navigation.pageSliderChanged(_:)),
            "original part action": controller.juzSlider.action == #selector(Navigation.juzSliderChanged(_:)),
            "original continuous page": controller.pageSlider.isContinuous,
            "original continuous part": controller.juzSlider.isContinuous,
            "original callback installed": model.onNavigationLimitsChanged != nil,
            "original lifecycle requested limits": model.updateCalls == 1,
            "original current labels": controller.pageCurrent.stringValue == "40" && controller.juzCurrent.stringValue == "3",
            "original range and part ticks": controller.pageSlider.minValue == 1 && controller.pageSlider.maxValue == 100
                && controller.juzSlider.minValue == 1 && controller.juzSlider.maxValue == 8
                && controller.juzSlider.numberOfTickMarks == 8 && controller.juzSlider.allowsTickMarkValuesOnly,
            "original popover close state": controller.xBtn.isHidden,
            "initial request trace empty": model.requests.isEmpty,
            "initial work slots empty": controller.fixturePageWorkItem() == nil && controller.fixturePartWorkItem() == nil,
            "no attached window": controller.view.window == nil,
            "no foreground application or window": isUnpresented(),
        ]
        setups.append(Setup(group: group, values: values))
        let failures = values.filter { !$0.value }.keys.sorted()
        if !failures.isEmpty {
            errors.append(contentsOf: failures.map { group + ": " + $0 })
            return nil
        }
        return (controller, model)
    }

    static func returnCurrent(_ axis: Axis) {
        let group = axis.rawValue + " return-current"
        guard let (c, m) = prepare(group) else { return }
        axis.send(axis.first, c)
        let pending = axis.item(c)
        check(group, "away immediate label", axis.label(c).stringValue, String(axis.first))
        check(group, "original item initially pending", pending != nil && pending?.isCancelled == false, true)
        axis.send(axis.current, c)
        check(group, "return immediate current label", axis.label(c).stringValue, String(axis.current))
        check(group, "original pending item cancelled", pending?.isCancelled == true, true)
        check(group, "same original item retained on early return", pending != nil && pending === axis.item(c), true)
        drain()
        check(group, "no stale request after original deadline", trace(m), "")
    }
    static func single(_ axis: Axis) {
        let group = axis.rawValue + " single-target"
        guard let (c, m) = prepare(group) else { return }
        axis.send(axis.first, c)
        let pending = axis.item(c)
        check(group, "target label immediately", axis.label(c).stringValue, String(axis.first))
        check(group, "original item exists", pending != nil, true)
        check(group, "original item not cancelled", pending?.isCancelled == false, true)
        check(group, "no immediate synchronous request", trace(m), "")
        drain()
        check(group, "one request after original deadline", trace(m), axis.request(axis.first))
        check(group, "opposite label unchanged", axis.oppositeLabel(c).stringValue, axis.oppositeCurrent)
    }
    static func coalesce(_ axis: Axis) {
        let group = axis.rawValue + " coalesce"
        guard let (c, m) = prepare(group) else { return }
        axis.send(axis.first, c)
        let first = axis.item(c)
        axis.send(axis.latest, c)
        let latest = axis.item(c)
        check(group, "first original item exists", first != nil, true)
        check(group, "first original item cancelled", first?.isCancelled == true, true)
        check(group, "new original item distinct", latest != nil && first !== latest, true)
        check(group, "latest target label", axis.label(c).stringValue, String(axis.latest))
        drain()
        check(group, "only latest request after original deadline", trace(m), axis.request(axis.latest))
        check(group, "latest item remains uncancelled", latest?.isCancelled == false, true)
    }
    static func noop(_ axis: Axis) {
        let group = axis.rawValue + " current-noop"
        guard let (c, m) = prepare(group) else { return }
        axis.send(axis.current, c)
        check(group, "current label unchanged", axis.label(c).stringValue, String(axis.current))
        check(group, "work slot remains nil", axis.item(c) == nil, true)
        drain()
        check(group, "no request after deadline", trace(m), "")
        check(group, "opposite work slot remains nil", axis.oppositeItem(c) == nil, true)
    }
    static func independent(_ cancelled: Axis) {
        let group = cancelled.rawValue + " independent-cancellation"
        guard let (c, m) = prepare(group) else { return }
        Axis.page.send(Axis.page.first, c)
        Axis.part.send(Axis.part.first, c)
        let item = cancelled.item(c)
        let other = cancelled.oppositeItem(c)
        check(group, "both original slots initially pending",
            item != nil && other != nil && item?.isCancelled == false && other?.isCancelled == false, true)
        cancelled.send(cancelled.current, c)
        check(group, "cancelled axis label restored", cancelled.label(c).stringValue, String(cancelled.current))
        check(group, "requested original item cancelled", item?.isCancelled == true, true)
        check(group, "opposite original item not cancelled", other?.isCancelled == false, true)
        drain()
        let opposite: Axis = cancelled == .page ? .part : .page
        check(group, "only opposite request after original deadline", trace(m), opposite.request(opposite.first))
        check(group, "opposite target label retained", opposite.label(c).stringValue, String(opposite.first))
    }
    static func execute() -> Int32 {
        _ = NSApplication.shared
        let before = state()
        if !isUnpresented() { errors.append("Initial application is foreground or has a presented window") }
        if errors.isEmpty {
            for axis in Axis.allCases { returnCurrent(axis) }
            for axis in Axis.allCases { single(axis) }
            for axis in Axis.allCases { coalesce(axis) }
            for axis in Axis.allCases { noop(axis) }
            for axis in Axis.allCases { independent(axis) }
        }
        if !isUnpresented() { errors.append("Final application is foreground or has a presented window") }
        if rows.count != 56 { errors.append("Expected 56 executed controls, observed \(rows.count)") }
        if setups.count != 10 { errors.append("Expected 10 original-nib groups, observed \(setups.count)") }
        let evidence = Evidence(checks: rows, setups: setups, setupErrors: errors,
            applicationBefore: before, applicationAfter: state(),
            bundleIdentifier: Bundle.main.bundleIdentifier, bundlePath: Bundle.main.bundlePath)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(evidence)
            FileHandle.standardOutput.write(data)
            FileHandle.standardOutput.write(Data([10]))
        } catch {
            FileHandle.standardError.write(Data("Evidence encoding failed: \(error)\n".utf8))
            return 2
        }
        return errors.isEmpty && rows.allSatisfy(\.passed) ? 0 : 1
    }
}

@main struct Main {
    @MainActor static func main() { exit(Controls.execute()) }
}
'''


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--swiftc", type=Path, required=True)
    args = parser.parse_args()
    repo, out = args.repo.resolve(), args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    started = time.time()
    inputs, generated = out / "inputs", out / "generated"
    inputs.mkdir()
    generated.mkdir()
    source_hashes = {}
    for path in [PRODUCT, NIB, *REFERENCES]:
        data = (repo / path).read_bytes()
        target = inputs / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        source_hashes[path] = {"sha256": digest(data), "bytes": len(data)}
    runner_data = Path(__file__).read_bytes()
    (inputs / "ReaderNavigationDebounceControls.py").write_bytes(runner_data)
    original = (repo / PRODUCT).read_text()
    transformed = original + INSPECTION
    assert transformed[:-len(INSPECTION)] == original
    (generated / "Navigation.swift").write_text(transformed)
    (generated / "ReaderBoundary.swift").write_text(BOUNDARY)
    (generated / "Driver.swift").write_text(DRIVER)
    nib_tree = ET.fromstring((repo / NIB).read_bytes())
    owner = nib_tree.find(".//customObject[@id='-2']")
    assert owner is not None and owner.attrib["customClass"] == "Navigation"
    assert owner.attrib["customModule"] == "Maktabah"
    actions = sorted((a.attrib["selector"], a.attrib["target"])
                     for a in nib_tree.findall(".//slider/connections/action"))
    assert actions == [("juzSliderChanged:", "-2"), ("pageSliderChanged:", "-2")], actions
    app = out / "NavigationControls.app"
    resources, macos = app / "Contents/Resources", app / "Contents/MacOS"
    resources.mkdir(parents=True)
    macos.mkdir()
    executable = macos / "NavigationControls"
    plist = {
        "CFBundleIdentifier": "org.otzaria.completion.navigation-debounce",
        "CFBundleExecutable": executable.name,
        "CFBundleName": "NavigationControls", "CFBundlePackageType": "APPL",
        "LSUIElement": True, "LSBackgroundOnly": False,
        "NSPrincipalClass": "NSApplication",
    }
    with (app / "Contents/Info.plist").open("wb") as stream:
        plistlib.dump(plist, stream, sort_keys=True)
    ibtool = subprocess.check_output(["xcrun", "--find", "ibtool"], text=True).strip()
    resource_command = [ibtool, "--compile", str(resources / "Navigation.nib"),
                        str(inputs / NIB), "--module", "Maktabah"]
    resource = subprocess.run(resource_command, capture_output=True, timeout=60)
    (out / "resource.stdout").write_bytes(resource.stdout)
    (out / "resource.stderr").write_bytes(resource.stderr)
    command = [str(args.swiftc), "-swift-version", "6", "-parse-as-library",
               "-module-name", "Maktabah", "-j", "1", "-module-cache-path",
               str(out / "module-cache"), str(generated / "Navigation.swift"),
               str(generated / "ReaderBoundary.swift"), str(generated / "Driver.swift"),
               "-o", str(executable)]
    compiler = None
    runtime = None
    evidence = {"checks": [], "setups": [], "setupErrors": []}
    if resource.returncode == 0:
        compiler = subprocess.run(command, capture_output=True, timeout=90)
        (out / "compile.stdout").write_bytes(compiler.stdout)
        (out / "compile.stderr").write_bytes(compiler.stderr)
        if compiler.returncode == 0:
            runtime = subprocess.run([str(executable)], capture_output=True, timeout=30)
            (out / "runtime.stdout").write_bytes(runtime.stdout)
            (out / "runtime.stderr").write_bytes(runtime.stderr)
            try:
                evidence = json.loads(runtime.stdout)
            except (json.JSONDecodeError, UnicodeDecodeError) as error:
                evidence["setupErrors"].append("Runtime evidence parse failed: " + str(error))
            (out / "CASES.json").write_text(json.dumps(evidence, indent=2) + "\n")
    generated_hashes = {p.name: digest(p.read_bytes()) for p in generated.iterdir() if p.is_file()}
    resource_hashes = {str(p.relative_to(resources)): digest(p.read_bytes())
                       for p in resources.rglob("*") if p.is_file()}
    metadata = {
        "source_hashes": source_hashes, "runner_sha256": digest(runner_data),
        "generated_hashes": generated_hashes, "inspection_sha256": digest(INSPECTION.encode()),
        "boundary_sha256": digest(BOUNDARY.encode()), "driver_sha256": digest(DRIVER.encode()),
        "compiler_sha256": digest(args.swiftc.read_bytes()),
        "ibtool_sha256": digest(Path(ibtool).read_bytes()),
        "compiler_version": subprocess.check_output([str(args.swiftc), "--version"], text=True),
        "sdk_path": subprocess.check_output(["xcrun", "--show-sdk-path"], text=True).strip(),
        "system": platform.platform(), "host": platform.node(),
        "resource_command": resource_command, "compile_command": command,
        "runtime_command": [str(executable)], "resource_hashes": resource_hashes,
        "bundle_plist_sha256": digest((app / "Contents/Info.plist").read_bytes()),
        "original_nib_actions": actions,
        "whole_original_source": PRODUCT, "only_source_adaptation": "read-only two-accessor appendix",
        "boundary": "stored reader properties and jump-request recording; no DB, original reader model or App acceptance",
    }
    (out / "INPUTS.json").write_text(json.dumps(metadata, indent=2) + "\n")
    checks = evidence["checks"]
    result = {
        "started_at": started, "finished_at": time.time(),
        "resource_exit": resource.returncode,
        "compile_exit": compiler.returncode if compiler else None,
        "runtime_exit": runtime.returncode if runtime else None,
        "passed": sum(x["passed"] for x in checks),
        "failed": sum(not x["passed"] for x in checks),
        "checks": checks, "setups": evidence["setups"],
        "setup_errors": evidence["setupErrors"],
        "inputs_sha256": digest((out / "INPUTS.json").read_bytes()),
        "executable_sha256": digest(executable.read_bytes()) if executable.exists() else None,
    }
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({k: v for k, v in result.items() if k not in ("checks", "setups")}))
    return 0 if (resource.returncode == 0 and compiler is not None and compiler.returncode == 0
                 and runtime is not None and runtime.returncode == 0 and len(checks) == 56
                 and len(evidence["setups"]) == 10 and not result["failed"]
                 and not result["setup_errors"]) else 1


if __name__ == "__main__":
    raise SystemExit(main())
