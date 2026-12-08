#!/usr/bin/env python3
"""Exercise the original Sidebar controller, original nib and actual AppKit rows.

Eleven complete original Swift sources compile unchanged. Three original helper
members are extracted verbatim into declared host containers. Never-used
application/database ports fail fast. No filter, datasource, selection or
controller implementation is copied or replaced. The original nib is unchanged.
Its decoded search-field recents autosave is disabled before test actions, in a
unique test bundle. No window is created, presented, activated or driven by HID.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import platform
import plistlib
import subprocess
import time
import xml.etree.ElementTree as ET

SOURCES = [
    "Source/Features/Reader/macOS/SidebarVC.swift",
    "Source/Features/Reader/Protocols/SidebarDelegate.swift",
    "Source/Features/Reader/Models/TOCNode.swift",
    "Source/Features/Reader/Models/TOC.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    "Source/UI/macOS/Add-On View/SearchField/DSFSearchField.swift",
    "Source/UI/macOS/ScrollView/RTLScrollView.swift",
    "Source/UI/macOS/Add-On View/BundledArabicTextField.swift",
    "Source/Core/Models/NotificationName.swift",
    "Source/Core/Configuration/AppLogger.swift",
]
REFERENCES = [
    "Source/Core/Configuration/ReusableFunc.swift",
    "Source/UI/macOS/Window/MainWindow.swift",
    "Source/Features/Reader/macOS/IbarotTextVC.swift",
    "Source/Features/Reader/macOS/ViewerSplitVC.swift",
    "Source/UI/macOS/SplitView/SplitVC.swift",
    "Source/Features/Library/macOS/LibraryVC.swift",
    "Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift",
    "Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift",
    "Source/Features/Reader/ViewModel/BookTOCViewModel.swift",
]
NIB = "Source/UI/macOS/XIB/Base.lproj/SidebarVC.xib"
BUNDLE_ID = "org.otzaria.completion.reader-toc-filter-refresh-29cba681"

PORTS = r'''
import Cocoa

// The real Sidebar only stores this unused database reference in this fixture.
// No database, source provider, window or app coordinator is implemented here.
final class BookConnection {
    init() { fatalError("Unexpected database construction in Sidebar controls") }
}
enum BackgroundColor {
    case unused
    var nsColor: NSColor {
        fatalError("Unexpected application theme route in Sidebar controls")
    }
}
// The original macOS font helper's platform type is AppKit's real NSFont.
typealias PlatformFont = NSFont
'''

DRIVER = r'''
import Cocoa

struct Check: Codable {
    let group: String
    let name: String
    let actual: String
    let expected: String
    let passed: Bool
}
struct Setup: Codable {
    let group: String
    let values: [String: Bool]
    let decodedRecentsAutosaveName: String?
}
struct AppState: Codable {
    let active: Bool
    let visibleWindows: Int
    let keyWindow: Bool
    let mainWindow: Bool
    let activationPolicy: Int
}
struct Evidence: Codable {
    let checks: [Check]
    let setups: [Setup]
    let setupErrors: [String]
    let applicationBefore: AppState
    let applicationAfter: AppState
    let bundleIdentifier: String?
    let bundlePath: String
    let defaultsBefore: [String: String]
    let defaultsAfter: [String: String]
}

@MainActor final class SelectionReceiver: SidebarDelegate {
    var selections: [String] = []
    func didSelectItem(_ id: Int) { selections.append("\(id):legacy") }
    func didSelectItem(_ id: Int, title: String) { selections.append("\(id):\(title)") }
}

@MainActor enum Controls {
    static var checks: [Check] = []
    static var setups: [Setup] = []
    static var errors: [String] = []

    static func state() -> AppState {
        AppState(active: NSApp.isActive,
            visibleWindows: NSApp.windows.filter(\.isVisible).count,
            keyWindow: NSApp.keyWindow != nil, mainWindow: NSApp.mainWindow != nil,
            activationPolicy: NSApp.activationPolicy().rawValue)
    }
    static func unpresented() -> Bool {
        !NSApp.isActive && NSApp.keyWindow == nil && NSApp.mainWindow == nil
            && !NSApp.windows.contains(where: \.isVisible)
    }
    static func ownDefaults() -> [String: String] {
        guard let id = Bundle.main.bundleIdentifier else { return ["missing bundle": "true"] }
        return (UserDefaults.standard.persistentDomain(forName: id) ?? [:])
            .mapValues { String(describing: $0) }
    }
    static func drain(_ seconds: TimeInterval = 0.02) {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            _ = RunLoop.main.run(mode: .default,
                before: min(deadline, Date().addingTimeInterval(0.005)))
        }
    }
    static func check(_ group: String, _ name: String, _ actual: String, _ expected: String) {
        checks.append(Check(group: group, name: name, actual: actual,
            expected: expected, passed: actual == expected))
    }
    static func check(_ group: String, _ name: String, _ actual: Bool, _ expected: Bool) {
        check(group, name, String(actual), String(expected))
    }
    static func ids(_ nodes: [TOCNode]) -> String {
        nodes.map { String($0.id) }.joined(separator: ",")
    }
    static func rowNodes(_ c: SidebarVC) -> [TOCNode] {
        (0..<c.outlineView.numberOfRows).compactMap { c.outlineView.item(atRow: $0) as? TOCNode }
    }
    static func cache(_ c: SidebarVC) -> String {
        c.idToRow.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: ",")
    }
    static func node(_ id: Int, _ title: String, level: Int = 0,
                     parent: Int? = nil, children: [TOCNode] = []) -> TOCNode {
        let n = TOCNode(backendTitle: title, level: level, sub: 0, id: id, parentId: parent)
        n.children = children
        return n
    }
    static func send(_ query: String, _ c: SidebarVC) {
        c.searchField.stringValue = query
        if !c.searchField.sendAction(c.searchField.action, to: c.searchField.target) {
            errors.append("Original nib search action did not dispatch")
        }
        drain()
    }
    static func chooseFirst(_ c: SidebarVC) {
        if c.outlineView.numberOfRows > 0 {
            c.outlineView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
        drain()
    }
    static func prepare(_ group: String) -> (SidebarVC, SelectionReceiver)? {
        let c = SidebarVC(nibName: "SidebarVC", bundle: .main)
        _ = c.view
        let outletOK = c.outlineView != nil && c.scrollView != nil && c.searchField != nil
            && c.searchContainer != nil && c.xBtn != nil
        guard outletOK else {
            setups.append(Setup(group: group, values: ["all original outlets": false],
                decodedRecentsAutosaveName: nil))
            errors.append(group + ": original nib outlet load failed")
            return nil
        }
        // Explicit test-only persistence seam. Preserve and record the decoded
        // original nib value, then disable autosave before sending any action.
        let originalAutosave = c.searchField.recentsAutosaveName
        c.searchField.recentsAutosaveName = nil
        let receiver = SelectionReceiver()
        c.delegate = receiver
        let values: [String: Bool] = [
            "all original outlets": outletOK,
            "original search target": c.searchField.target === c,
            "original search action": c.searchField.action == #selector(SidebarVC.searchContents(_:)),
            "original datasource": c.outlineView.dataSource === c,
            "original delegate": c.outlineView.delegate === c,
            "original search callback": c.searchField.searchSubmitCallback != nil,
            "original single selection": !c.outlineView.allowsMultipleSelection,
            "original empty selection allowed": c.outlineView.allowsEmptySelection,
            "original RTL scroll class": c.scrollView is RTLScrollView,
            "original search class": type(of: c.searchField!) == DSFSearchField.self,
            "original column": c.outlineView.tableColumns.count == 1,
            "original nib autosave decoded": originalAutosave == "TOCSearchField",
            "fixture autosave disabled": c.searchField.recentsAutosaveName == nil,
            "initial tree and lookup empty": c.tocTree.isEmpty && c.flatNodes.isEmpty
                && c.filteredTree.isEmpty && c.idToRow.isEmpty,
            "initial query empty": c.searchField.stringValue.isEmpty && !c.isFiltering,
            "initial outline empty": c.outlineView.numberOfRows == 0,
            "initial delegate trace empty": receiver.selections.isEmpty,
            "no attached window": c.view.window == nil,
            "no presented application": unpresented(),
        ]
        setups.append(Setup(group: group, values: values,
            decodedRecentsAutosaveName: originalAutosave))
        let failed = values.filter { !$0.value }.keys.sorted()
        if !failed.isEmpty {
            errors.append(contentsOf: failed.map { group + ": " + $0 })
            return nil
        }
        return (c, receiver)
    }

    static func matchingReplacement() {
        let g = "matching replacement"
        guard let (c, receiver) = prepare(g) else { return }
        let old = node(101, "Needle old")
        c.updateTOC([old, node(102, "Other")])
        send("needle", c)
        check(g, "initial filtered IDs", ids(c.filteredTree), "101")
        check(g, "initial native rows", ids(rowNodes(c)), "101")
        let fresh = node(201, "Needle new")
        c.updateTOC([fresh, node(202, "Other")])
        check(g, "new original roots", ids(c.tocTree), "201,202")
        check(g, "new original flattened source", ids(c.flatNodes), "201,202")
        check(g, "current filtered IDs", ids(c.filteredTree), "201")
        check(g, "current native rows", ids(rowNodes(c)), "201")
        check(g, "current native row title", rowNodes(c).first?.bab ?? "<none>", "Needle new")
        check(g, "native row is fresh object", rowNodes(c).first === fresh, true)
        check(g, "current lookup cache", cache(c), "201:0")
        check(g, "old object absent from outline", c.outlineView.row(forItem: old) == -1, true)
        check(g, "no unsolicited selection", receiver.selections.joined(separator: ","), "")
        chooseFirst(c)
        check(g, "original delegate gets current node", receiver.selections.joined(separator: ","), "201:Needle new")
        check(g, "query preserved", c.searchField.stringValue, "needle")
    }

    static func sameIDReplacement() {
        let g = "same ID fresh object"
        guard let (c, receiver) = prepare(g) else { return }
        let old = node(301, "needle old")
        c.updateTOC([old])
        send("needle", c)
        check(g, "initial native identity", rowNodes(c).first === old, true)
        let fresh = node(301, "needle replacement")
        c.updateTOC([fresh])
        check(g, "filtered identity refreshed", c.filteredTree.first === fresh, true)
        check(g, "native identity refreshed", rowNodes(c).first === fresh, true)
        check(g, "native title refreshed", rowNodes(c).first?.bab ?? "<none>", "needle replacement")
        check(g, "same ID lookup preserved", cache(c), "301:0")
        chooseFirst(c)
        check(g, "original delegate gets replacement title", receiver.selections.joined(separator: ","), "301:needle replacement")
        check(g, "query preserved", c.searchField.stringValue, "needle")
    }

    static func noMatches() {
        let g = "replacement has no matches"
        guard let (c, receiver) = prepare(g) else { return }
        let old = node(401, "needle old")
        c.updateTOC([old])
        send("needle", c)
        check(g, "initial match present", ids(rowNodes(c)), "401")
        c.updateTOC([node(402, "unrelated")])
        check(g, "new flattened source", ids(c.flatNodes), "402")
        check(g, "filtered results empty", ids(c.filteredTree), "")
        check(g, "native rows empty", ids(rowNodes(c)), "")
        check(g, "lookup cache empty", cache(c), "")
        check(g, "old object absent", c.outlineView.row(forItem: old) == -1, true)
        check(g, "no selection request", receiver.selections.joined(separator: ","), "")
        check(g, "query preserved", c.searchField.stringValue, "needle")
    }

    static func emptyReplacement() {
        let g = "replacement is empty"
        guard let (c, receiver) = prepare(g) else { return }
        let old = node(501, "needle old")
        c.updateTOC([old])
        send("needle", c)
        check(g, "initial match present", ids(rowNodes(c)), "501")
        c.updateTOC([])
        check(g, "new flattened source empty", ids(c.flatNodes), "")
        check(g, "filtered results empty", ids(c.filteredTree), "")
        check(g, "native rows empty", ids(rowNodes(c)), "")
        check(g, "lookup cache empty", cache(c), "")
        check(g, "old object absent", c.outlineView.row(forItem: old) == -1, true)
        check(g, "no selection request", receiver.selections.joined(separator: ","), "")
        check(g, "query preserved", c.searchField.stringValue, "needle")
    }

    static func lateMatches() {
        let g = "late matching source"
        guard let (c, receiver) = prepare(g) else { return }
        c.updateTOC([node(601, "other")])
        send("משנה", c)
        check(g, "initial no matches", ids(rowNodes(c)), "")
        let fresh = node(602, "משנה חדשה")
        c.updateTOC([fresh, node(603, "else")])
        check(g, "new flattened source", ids(c.flatNodes), "602,603")
        check(g, "new match visible in filter", ids(c.filteredTree), "602")
        check(g, "new match visible in native outline", ids(rowNodes(c)), "602")
        check(g, "native row is fresh object", rowNodes(c).first === fresh, true)
        check(g, "current lookup cache", cache(c), "602:0")
        chooseFirst(c)
        check(g, "original delegate gets late match", receiver.selections.joined(separator: ","), "602:משנה חדשה")
        check(g, "query preserved", c.searchField.stringValue, "משנה")
    }

    static func paddedQuery() {
        let g = "padded original search action"
        guard let (c, receiver) = prepare(g) else { return }
        c.updateTOC([node(701, "Needle old")])
        send("  needle  ", c)
        check(g, "original action trims for matching", ids(rowNodes(c)), "701")
        c.updateTOC([node(702, "NEEDLE new")])
        check(g, "query field retained verbatim", c.searchField.stringValue, "  needle  ")
        check(g, "current original case-insensitive filter", ids(c.filteredTree), "702")
        check(g, "current native row", ids(rowNodes(c)), "702")
        check(g, "current lookup cache", cache(c), "702:0")
        check(g, "no unsolicited selection", receiver.selections.joined(separator: ","), "")
        chooseFirst(c)
        check(g, "original delegate gets current match", receiver.selections.joined(separator: ","), "702:NEEDLE new")
    }

    static func clearQuery() {
        let g = "clear query after replacement"
        guard let (c, receiver) = prepare(g) else { return }
        c.updateTOC([node(801, "needle old")])
        send("needle", c)
        let child = node(803, "child", level: 1, parent: 802)
        let parent = node(802, "needle new", children: [child])
        c.updateTOC([parent, node(804, "other")])
        check(g, "active filter uses new parent", ids(c.filteredTree), "802")
        check(g, "original active hierarchy retained", ids(rowNodes(c)), "802,803")
        check(g, "original search expands current parent", c.outlineView.isItemExpanded(parent), true)
        send("", c)
        check(g, "filtering retired", c.isFiltering, false)
        check(g, "filtered array cleared", ids(c.filteredTree), "")
        check(g, "current original unfiltered hierarchy", ids(rowNodes(c)), "802,803,804")
        check(g, "current unfiltered lookup cache", cache(c), "802:0,803:1,804:2")
        check(g, "original clear action expands hierarchy", c.outlineView.isItemExpanded(parent), true)
        check(g, "query empty", c.searchField.stringValue, "")
        check(g, "no unsolicited selection", receiver.selections.joined(separator: ","), "")
    }

    static func ordinaryHierarchy() {
        let g = "ordinary hierarchy and cleanup"
        guard let (c, receiver) = prepare(g) else { return }
        let child = TOCNode(from: TOC(bab: "child", level: 1, sub: 0, id: 902, parentId: 901))
        let parent = TOCNode(from: TOC(bab: "parent", level: 0, sub: 0, id: 901))
        parent.children = [child]
        c.updateTOC([parent, node(903, "other")])
        check(g, "filtering remains off", c.isFiltering, false)
        check(g, "original root IDs", ids(c.tocTree), "901,903")
        check(g, "original flattened IDs", ids(c.flatNodes), "901,902,903")
        check(g, "filtered source remains empty", ids(c.filteredTree), "")
        check(g, "normal reload keeps collapsed roots", ids(rowNodes(c)), "901,903")
        check(g, "normal lookup cache", cache(c), "901:0,903:1")
        c.selectNode(child, path: [parent, child])
        check(g, "original selection expands path", ids(rowNodes(c)), "901,902,903")
        check(g, "original selected object", (c.outlineView.item(atRow: c.outlineView.selectedRow) as? TOCNode) === child, true)
        check(g, "original selection re-enables delegate", c.enableDelegate, true)
        check(g, "programmatic original selection suppresses callback", receiver.selections.joined(separator: ","), "")
        c.cleanUpOutlineView()
        check(g, "cleanup clears original tree arrays", c.tocTree.isEmpty && c.flatNodes.isEmpty && c.filteredTree.isEmpty, true)
        check(g, "cleanup clears lookup", cache(c), "")
        check(g, "cleanup clears native rows", ids(rowNodes(c)), "")
        check(g, "cleanup clears query", c.searchField.stringValue, "")
    }

    static func unchangedSource() {
        let g = "unchanged original source"
        guard let (c, receiver) = prepare(g) else { return }
        let child = node(1002, "other child", level: 1, parent: 1001)
        let parent = node(1001, "needle parent", children: [child])
        c.updateTOC([parent])
        send("needle", c)
        check(g, "initial original parent match", ids(c.filteredTree), "1001")
        check(g, "initial original hierarchy", ids(rowNodes(c)), "1001,1002")
        c.updateTOC([parent])
        check(g, "original flat source stable", ids(c.flatNodes), "1001,1002")
        check(g, "unchanged filter stable", ids(c.filteredTree), "1001")
        check(g, "unchanged native hierarchy stable", ids(rowNodes(c)), "1001,1002")
        check(g, "original parent identity stable", rowNodes(c).first === parent, true)
        check(g, "original lookup stable", cache(c), "1001:0,1002:1")
        check(g, "query preserved", c.searchField.stringValue, "needle")
        check(g, "no unsolicited selection", receiver.selections.joined(separator: ","), "")
        c.outlineView.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        drain()
        check(g, "original descendant selection remains available", receiver.selections.joined(separator: ","), "1002:other child")
    }

    static func execute() -> Int32 {
        _ = NSApplication.shared
        let before = state()
        let defaultsBefore = ownDefaults()
        if !unpresented() { errors.append("Initial application or window is presented") }
        if Bundle.main.bundleIdentifier != "__BUNDLE_ID__" { errors.append("Unexpected fixture bundle ID") }
        if !defaultsBefore.isEmpty { errors.append("Fixture defaults domain was not empty before nib load") }
        if errors.isEmpty {
            matchingReplacement()
            sameIDReplacement()
            noMatches()
            emptyReplacement()
            lateMatches()
            paddedQuery()
            clearQuery()
            ordinaryHierarchy()
            unchangedSource()
        }
        drain()
        let defaultsAfter = ownDefaults()
        if !defaultsAfter.isEmpty { errors.append("Fixture defaults domain acquired persisted values") }
        if !unpresented() { errors.append("Final application or window is presented") }
        if checks.count != __EXPECTED_COUNT__ { errors.append("Expected __EXPECTED_COUNT__ controls, observed \(checks.count)") }
        if setups.count != 9 { errors.append("Expected 9 original-nib groups, observed \(setups.count)") }
        if Set(checks.map { $0.group + "/" + $0.name }).count != checks.count {
            errors.append("Duplicate control identity")
        }
        let evidence = Evidence(checks: checks, setups: setups, setupErrors: errors,
            applicationBefore: before, applicationAfter: state(),
            bundleIdentifier: Bundle.main.bundleIdentifier, bundlePath: Bundle.main.bundlePath,
            defaultsBefore: defaultsBefore, defaultsAfter: defaultsAfter)
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            FileHandle.standardOutput.write(try encoder.encode(evidence))
            FileHandle.standardOutput.write(Data([10]))
        } catch {
            FileHandle.standardError.write(Data("Evidence encoding failed: \(error)\n".utf8))
            return 2
        }
        return errors.isEmpty && checks.allSatisfy(\.passed) ? 0 : 1
    }
}

@main struct Main {
    @MainActor static func main() { exit(Controls.execute()) }
}
'''

EXPECTED_COUNT = 85
DRIVER = DRIVER.replace("__BUNDLE_ID__", BUNDLE_ID).replace("__EXPECTED_COUNT__", str(EXPECTED_COUNT))


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def member(text: str, signature: str) -> str:
    """Extract only these known balanced original bodies, with no substitutions."""
    assert text.count(signature) == 1, signature
    start = text.index(signature)
    start = text.rfind("\n", 0, start) + 1
    brace = text.index("{", start)
    depth = 0
    for i in range(brace, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return text[start:i + 1] + "\n"
    raise ValueError("Unterminated original member: " + signature)


def main() -> int:
    p = argparse.ArgumentParser()
    p.add_argument("--repo", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--swiftc", type=Path, required=True)
    args = p.parse_args()
    repo, out = args.repo.resolve(), args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    inputs, generated = out / "inputs", out / "generated"
    inputs.mkdir()
    generated.mkdir()
    started = time.time()
    source_hashes = {}
    for path in [*SOURCES, *REFERENCES, NIB]:
        data = (repo / path).read_bytes()
        dest = inputs / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
        source_hashes[path] = {"sha256": sha(data), "bytes": len(data)}
    runner = Path(__file__).read_bytes()
    (inputs / Path(__file__).name).write_bytes(runner)
    # All eleven compilation files are exact complete original inputs.
    original_compile = []
    for path in SOURCES:
        dest = generated / Path(path).name
        assert not dest.exists(), "Duplicate source basename"
        dest.write_bytes((inputs / path).read_bytes())
        original_compile.append(dest)
    reuse = (inputs / REFERENCES[0]).read_text()
    window = (inputs / REFERENCES[1]).read_text()
    members = {
        "bundledArabicFont.swift": member(reuse, "static func bundledArabicFont("),
        "setupSearchField.swift": member(reuse, "static func setupSearchField("),
        "rtl.swift": member(window, "static var rtl: Bool"),
    }
    for name, body in members.items():
        (out / name).write_text(body)
    helper = ("import Cocoa\n@MainActor enum ReusableFunc {\n"
              + members["bundledArabicFont.swift"] + members["setupSearchField.swift"]
              + "}\n@MainActor enum MainWindow {\n" + members["rtl.swift"] + "}\n")
    (generated / "OriginalHelperMembers.swift").write_text(helper)
    (generated / "UnusedApplicationPorts.swift").write_text(PORTS)
    (generated / "Driver.swift").write_text(DRIVER)
    tree = ET.fromstring((inputs / NIB).read_bytes())
    owner = tree.find(".//customObject[@id='-2']")
    assert owner is not None and owner.attrib["customClass"] == "SidebarVC"
    assert owner.attrib["customModule"] == "Maktabah"
    actions = sorted((a.attrib["selector"], a.attrib["target"])
                     for a in tree.findall(".//searchField/connections/action"))
    assert actions == [("searchContents:", "-2")]
    nib_autosaves = [x.attrib.get("recentsAutosaveName")
                    for x in tree.findall(".//searchFieldCell")]
    assert nib_autosaves == ["TOCSearchField"]
    app = out / "SidebarControls.app"
    resources, macos = app / "Contents/Resources", app / "Contents/MacOS"
    resources.mkdir(parents=True)
    macos.mkdir()
    executable = macos / "SidebarControls"
    plist = {"CFBundleIdentifier": BUNDLE_ID, "CFBundleExecutable": executable.name,
             "CFBundleName": "SidebarControls", "CFBundlePackageType": "APPL",
             "LSUIElement": True, "LSBackgroundOnly": False,
             "NSPrincipalClass": "NSApplication"}
    with (app / "Contents/Info.plist").open("wb") as f:
        plistlib.dump(plist, f, sort_keys=True)
    ibtool = subprocess.check_output(["xcrun", "--find", "ibtool"], text=True).strip()
    resource_command = [ibtool, "--compile", str(resources / "SidebarVC.nib"),
                        str(inputs / NIB), "--module", "Maktabah"]
    resource = subprocess.run(resource_command, capture_output=True, timeout=60)
    (out / "resource.stdout").write_bytes(resource.stdout)
    (out / "resource.stderr").write_bytes(resource.stderr)
    command = [str(args.swiftc), "-swift-version", "6", "-parse-as-library",
               "-module-name", "Maktabah", "-j", "1", "-module-cache-path",
               str(out / "module-cache"), *map(str, original_compile),
               str(generated / "OriginalHelperMembers.swift"),
               str(generated / "UnusedApplicationPorts.swift"),
               str(generated / "Driver.swift"), "-o", str(executable)]
    compiler = runtime = None
    evidence = {"checks": [], "setups": [], "setupErrors": []}
    if resource.returncode == 0:
        compiler = subprocess.run(command, capture_output=True, timeout=120)
        (out / "compile.stdout").write_bytes(compiler.stdout)
        (out / "compile.stderr").write_bytes(compiler.stderr)
        if compiler.returncode == 0:
            runtime = subprocess.run([str(executable)], capture_output=True, timeout=40)
            (out / "runtime.stdout").write_bytes(runtime.stdout)
            (out / "runtime.stderr").write_bytes(runtime.stderr)
            try:
                evidence = json.loads(runtime.stdout)
            except (json.JSONDecodeError, UnicodeDecodeError) as error:
                evidence["setupErrors"].append("Runtime evidence parse failed: " + str(error))
            (out / "CASES.json").write_text(json.dumps(evidence, ensure_ascii=False, indent=2) + "\n")
    resource_hashes = {str(f.relative_to(resources)): sha(f.read_bytes())
                       for f in resources.rglob("*") if f.is_file()}
    metadata = {
        "source_hashes": source_hashes, "runner_sha256": sha(runner),
        "generated_hashes": {f.name: sha(f.read_bytes()) for f in generated.iterdir() if f.is_file()},
        "member_hashes": {name: sha(body.encode()) for name, body in members.items()},
        "helper_sha256": sha(helper.encode()), "ports_sha256": sha(PORTS.encode()),
        "driver_sha256": sha(DRIVER.encode()),
        "compiler_sha256": sha(args.swiftc.read_bytes()),
        "ibtool_sha256": sha(Path(ibtool).read_bytes()),
        "compiler_version": subprocess.check_output([str(args.swiftc), "--version"], text=True),
        "sdk_path": subprocess.check_output(["xcrun", "--show-sdk-path"], text=True).strip(),
        "host": platform.node(), "system": platform.platform(),
        "resource_command": resource_command, "compile_command": command,
        "runtime_command": [str(executable)], "resource_hashes": resource_hashes,
        "bundle_plist_sha256": sha((app / "Contents/Info.plist").read_bytes()),
        "whole_original_sources": SOURCES, "unchanged_reference_inputs": REFERENCES,
        "original_nib_search_actions": actions, "original_nib_autosave_names": nib_autosaves,
        "test_persistence_boundary": "Unique bundle defaults domain; original decoded recents autosave set to nil before actions, original nib unchanged.",
        "application_boundary": "Three verbatim original helper members; canonical NSFont alias; unused BookConnection and BackgroundColor ports fail fast. No window/DB/App/native campaign.",
    }
    (out / "INPUTS.json").write_text(json.dumps(metadata, ensure_ascii=False, indent=2) + "\n")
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
        "inputs_sha256": sha((out / "INPUTS.json").read_bytes()),
        "executable_sha256": sha(executable.read_bytes()) if executable.exists() else None,
    }
    (out / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps({k: v for k, v in result.items() if k not in ("checks", "setups")}))
    return 0 if (resource.returncode == 0 and compiler is not None and compiler.returncode == 0
                 and runtime is not None and runtime.returncode == 0 and len(checks) == EXPECTED_COUNT
                 and len(evidence["setups"]) == 9 and not result["failed"]
                 and not result["setup_errors"]
                 and all(all(s["values"].values()) for s in evidence["setups"])) else 1


if __name__ == "__main__":
    raise SystemExit(main())
