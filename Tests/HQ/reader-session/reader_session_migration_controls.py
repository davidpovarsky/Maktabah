#!/usr/bin/env python3
"""Original reader-session migration against disposable macOS files.

The complete manager and all model/codec source files are compiled. The manager
has exactly one reversible ApplicationSupport-directory substitution. The two
needed UserDefaults properties and their key enum are verbatim declarations from
the original broad file. AppDelegate and alert-only ReusableFunc host boundaries
fail immediately if called; neither is part of the exercised persistence path.
No persistence/model/FileManager/encoder double or real user-session file is used.
"""

import argparse
import hashlib
import json
import pathlib
import platform
import subprocess
import time

MANAGER = "Source/Core/TextProcessing/ReaderStateManager.swift"
DEFAULTS = "Source/Core/Configuration/UserDefaults.swift"
SOURCES = [
    MANAGER,
    "Source/Core/AppCoordinator/AppMode.swift",
    "Source/Features/Reader/Models/ReaderState.swift",
    "Source/Core/ViewModels/Protocols/ViewModelProtocols.swift",
    "Source/Core/Configuration/AppLogger.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift",
    "Source/Features/Library/Models/BooksData.swift",
    "Source/Features/Narrator/Models/Rowi.swift",
    "Source/Features/Narrator/Models/TarjamahResult.swift",
    "Source/Features/Narrator/Models/TarjamahMen.swift",
    "Source/Features/Narrator/Models/TabaqaGroup.swift",
    "Source/Features/Search/Models/SearchResultItem.swift",
    "Source/Features/Search/Models/CopyableResult.swift",
    "Source/Core/TextProcessing/StringInterner.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    "Source/Core/TextProcessing/String+TextCleaning.swift",
    "Source/Core/Configuration/Typhography/ArabicFont.swift",
    "Source/Extensions/NSAttributedString+Archiving.swift",
]
LOOKUP = "let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]"
ISOLATED_LOOKUP = "let appSupport = URL(fileURLWithPath: CommandLine.arguments[1])"

HOST_BOUNDARIES = r'''import AppKit
import Foundation

// Persistence tests never enter the original app-lifecycle or alert pathways.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    func scheduleSessionSave() { preconditionFailure("Unexpected AppDelegate boundary call") }
}
@MainActor class ReusableFunc {
    static func showAlert(title: String, message: String) {
        preconditionFailure("Unexpected alert boundary call")
    }
}
'''

DRIVER = r'''import Foundation
import AppKit
import CryptoKit
import Darwin

struct Check: Codable { let name: String; let passed: Bool; let detail: String }
struct Evidence: Codable {
    let mode: String
    let checks: [Check]
    let observations: [String: String]
    let setupError: String?
}
struct FileStamp: Equatable {
    let data: Data
    let inode: UInt64
}
enum SetupError: Error { case invalid(String) }

@main @MainActor
struct ReaderSessionMigrationControls {
    static let fm = FileManager.default
    static var checks: [Check] = []
    static var observations: [String: String] = [:]
    static var root: URL { URL(fileURLWithPath: CommandLine.arguments[1]) }
    static var mode: String { CommandLine.arguments[2] }
    static var directory: URL { root.appendingPathComponent("Maktabah/States", isDirectory: true) }
    static var destination: URL { directory.appendingPathComponent("tabs_session.json") }
    static let filenames = ["viewer_state.json", "search_state.json", "author_state.json"]

    static func check(_ label: String, _ value: Bool, _ detail: String = "") {
        checks.append(Check(name: label, passed: value, detail: detail))
    }
    static func require(_ value: Bool, _ detail: String) throws {
        if !value { throw SetupError.invalid(detail) }
    }
    static func encoded<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(value)
    }
    static func stamp(_ url: URL) throws -> FileStamp {
        let attributes = try fm.attributesOfItem(atPath: url.path)
        guard let inode = attributes[.systemFileNumber] as? NSNumber else {
            throw SetupError.invalid("Missing inode: \(url.path)")
        }
        return FileStamp(data: try Data(contentsOf: url), inode: inode.uint64Value)
    }
    static func recordStamp(_ label: String, _ value: FileStamp) {
        observations[label + ".sha256"] = SHA256.hash(data: value.data).map { String(format: "%02x", $0) }.joined()
        observations[label + ".inode"] = String(value.inode)
    }
    static func retained(_ label: String, _ url: URL, _ before: FileStamp) {
        let after = try? stamp(url)
        check(label + " bytes retained", after?.data == before.data)
        check(label + " inode retained", after?.inode == before.inode)
        if let after { recordStamp(label + ".after", after) }
    }
    static func richState(_ number: Int) -> ReaderState {
        let locator = TextLocator(backend: .otzaria, workKey: "\(number)", position: .legacyLine(number + 5))
        var state = ReaderState()
        state.currentBook = BooksData(id: number, book: "בְּרֵאשִׁית ספר \(number)", archive: 7, muallif: 11,
                                     bithoqoh: "מקור \(number)", info: "מידע \(number)", backendLocator: locator)
        state.currentLocator = locator
        state.currentPage = number + 1
        state.currentID = number + 2
        state.currentPart = number + 3
        state.currentRowi = Rowi(id: number + 4, name: "שם \(number)", tabaqa: "F", isoName: "מקור \(number)")
        state.isSidebarCollapsed = number % 2 == 0
        state.expandedNodeIDs = [number, number + 9, number + 13]
        state.sidebarScrollPosition = CGPoint(x: 3.5, y: CGFloat(number + 71))
        state.authorDisplayMode = .bookContent
        state.scrollPosition = CGPoint(x: 2.25, y: CGFloat(number + 101))
        state.selectedRange = NSRange(location: number, length: 7)
        state.studyLayout = .init(mode: .parallel, activeSourceLocator: locator)
        let attributed = NSAttributedString(string: "מקור עברי😀 \(number)", attributes: [
            .foregroundColor: NSColor.blue,
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ])
        state.authorTarjamahResults = [TarjamahResult(
            tarjamah: TarjamahMen(name: "תיאור \(number)", bk: number, id: number + 17, bookTitle: "כותרת", archive: 7),
            content: "תוכן \(number)", attributedText: attributed)]
        state.authorRowiMode = "fullSearch"
        state.authorSearchQuery = "מקור \(number)"
        state.searchResults = [SearchResultItem(archive: "Otzaria", tableName: "\(number)", bookId: number,
            bookTitle: "כותרת \(number)", page: number + 1, part: number + 3,
            attributedText: attributed, backendLocator: locator, locationDisplayText: "מיקום \(number)",
            highlightTerms: ["מקור"], versionTitle: "מקור", resultLanguage: "he", backendHitID: "hit-\(number)")]
        state.searchQuery = "בְּרֵאשִׁית😀 \(number)"
        state.searchModeRaw = 2
        state.searchNearDistance = 17
        return state
    }
    static func snapshot(_ number: Int, mode: AppMode = .search) -> TabStateSnapshot {
        .init(currentModeRaw: mode.rawValue, viewerState: richState(number),
              searchState: richState(number + 100), authorState: richState(number + 200))
    }
    static func verifyState(_ actual: ReaderState?, _ expected: ReaderState, _ label: String) {
        check(label + " book identity", actual != nil && actual?.currentBook?.id == expected.currentBook?.id &&
              actual?.currentBook?.book == expected.currentBook?.book && actual?.currentBook?.backendLocator == expected.currentBook?.backendLocator &&
              actual?.currentBook?.bithoqoh == expected.currentBook?.bithoqoh && actual?.currentBook?.info == expected.currentBook?.info)
        check(label + " canonical reading position", actual != nil && actual?.currentLocator == expected.currentLocator &&
              actual?.currentPage == expected.currentPage && actual?.currentID == expected.currentID && actual?.currentPart == expected.currentPart &&
              actual?.scrollPosition == expected.scrollPosition && actual?.selectedRange == expected.selectedRange)
        check(label + " sidebar and study state", actual != nil && actual?.expandedNodeIDs == expected.expandedNodeIDs &&
              actual?.sidebarScrollPosition == expected.sidebarScrollPosition && actual?.isSidebarCollapsed == expected.isSidebarCollapsed && actual?.studyLayout == expected.studyLayout)
        check(label + " search metadata", actual != nil && actual?.searchQuery == expected.searchQuery && actual?.searchModeRaw == expected.searchModeRaw &&
              actual?.searchNearDistance == expected.searchNearDistance && actual?.searchResults?.count == expected.searchResults?.count &&
              actual?.searchResults?.first?.stableID == expected.searchResults?.first?.stableID && actual?.searchResults?.first?.highlightTerms == expected.searchResults?.first?.highlightTerms)
        check(label + " original rich search codec", actual != nil &&
              (actual?.searchResults?.first?.attributedText.isEqual(to: expected.searchResults?.first?.attributedText ?? NSAttributedString(string: "")) ?? (expected.searchResults == nil)))
        check(label + " author and original rich codec", actual != nil && actual?.currentRowi?.id == expected.currentRowi?.id &&
              actual?.authorDisplayMode == expected.authorDisplayMode && actual?.authorRowiMode == expected.authorRowiMode &&
              actual?.authorSearchQuery == expected.authorSearchQuery && actual?.authorTarjamahResults?.first?.content == expected.authorTarjamahResults?.first?.content &&
              (actual?.authorTarjamahResults?.first?.attributedText.isEqual(to: expected.authorTarjamahResults?.first?.attributedText ?? NSAttributedString(string: "")) ?? (expected.authorTarjamahResults == nil)))
    }
    static func verifySession(_ actual: WindowTabsSession?, _ expected: WindowTabsSession, _ label: String) {
        check(label + " selected tab", actual?.selectedTabIndex == expected.selectedTabIndex)
        check(label + " tab count", actual?.tabs.count == expected.tabs.count)
        for (index, tab) in expected.tabs.enumerated() {
            let saved = actual.flatMap { $0.tabs.indices.contains(index) ? $0.tabs[index] : nil }
            check(label + " tab\(index) mode", saved?.currentModeRaw == tab.currentModeRaw)
            verifyState(saved?.viewerState, tab.viewerState, label + " tab\(index) viewer")
            verifyState(saved?.searchState, tab.searchState, label + " tab\(index) search")
            verifyState(saved?.authorState, tab.authorState, label + " tab\(index) author")
        }
    }
    static func seedLegacy(_ states: [ReaderState]) throws -> [FileStamp] {
        try states.enumerated().map { index, state in
            let file = directory.appendingPathComponent(filenames[index])
            try encoded(state).write(to: file)
            let value = try stamp(file)
            recordStamp(filenames[index] + ".before", value)
            return value
        }
    }
    static func blocker() throws -> URL {
        try fm.createDirectory(at: destination, withIntermediateDirectories: false)
        let sentinel = destination.appendingPathComponent("owned-blocker.txt")
        try Data("Disposable write blocker; preserve this file".utf8).write(to: sentinel)
        return sentinel
    }

    static func run() throws {
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        switch mode {
        case "blocked-migration-retry", "successful-migration":
            let expectedTab = snapshot(11, mode: UserDefaults.standard.lastAppMode)
            let expected = WindowTabsSession(selectedTabIndex: 0, tabs: [expectedTab])
            let originals = try seedLegacy([expectedTab.viewerState, expectedTab.searchState, expectedTab.authorState])
            if mode == "blocked-migration-retry" {
                let obstruction = try blocker()
                let before = try stamp(obstruction)
                let loaded = ReaderStateManager.loadTabsSession()
                verifySession(loaded, expected, "failed-write in-memory migration")
                for index in filenames.indices { retained(filenames[index], directory.appendingPathComponent(filenames[index]), originals[index]) }
                retained("blocking directory child", obstruction, before)
                try fm.removeItem(at: destination)
                let retry = ReaderStateManager.loadTabsSession()
                verifySession(retry, expected, "retry from retained original files")
                check("retry created a durable session", (try? JSONDecoder().decode(WindowTabsSession.self, from: Data(contentsOf: destination))) != nil)
            } else {
                verifySession(ReaderStateManager.loadTabsSession(), expected, "successful original migration")
                let saved = try stamp(destination)
                verifySession(ReaderStateManager.loadTabsSession(), expected, "original cold-load path")
                retained("cold load leaves durable file untouched", destination, saved)
            }
            for filename in filenames { check("successful migration removes " + filename, !fm.fileExists(atPath: directory.appendingPathComponent(filename).path)) }
        case "normal-save":
            let expected = WindowTabsSession(selectedTabIndex: 1, tabs: [snapshot(21, mode: .viewer), snapshot(41, mode: .narrator)])
            let saved: Any = ReaderStateManager.saveTabsSession(expected)
            observations["saveReturnType"] = String(reflecting: type(of: saved))
            check("save returns durable success", saved as? Bool == true)
            verifySession(ReaderStateManager.loadTabsSession(), expected, "normal two-tab save and load")
            var updated = expected
            updated.selectedTabIndex = 0
            updated.tabs[0].viewerState.currentPage = 777
            let updatedResult: Any = ReaderStateManager.saveTabsSession(updated)
            check("replacement save returns durable success", updatedResult as? Bool == true)
            verifySession(ReaderStateManager.loadTabsSession(), updated, "normal atomic replacement")
        case "encoder-failure":
            let expected = WindowTabsSession(selectedTabIndex: 0, tabs: [snapshot(51)])
            ReaderStateManager.saveTabsSession(expected)
            let original = try stamp(destination)
            var impossible = expected
            impossible.tabs[0].viewerState.scrollPosition = CGPoint(x: CGFloat.nan, y: 20)
            let result: Any = ReaderStateManager.saveTabsSession(impossible)
            check("encoding failure returns false", result as? Bool == false)
            retained("encoding failure keeps durable session", destination, original)
            verifySession(ReaderStateManager.loadTabsSession(), expected, "session after rejected non-finite encoding")
        case "direct-write-blocker":
            let child = try blocker()
            let before = try stamp(child)
            let expected = WindowTabsSession(selectedTabIndex: 0, tabs: [snapshot(61)])
            let result: Any = ReaderStateManager.saveTabsSession(expected)
            check("filesystem write failure returns false", result as? Bool == false)
            retained("direct-write blocker retained", child, before)
        case "partial-legacy":
            let viewer = richState(71)
            _ = try seedLegacy([viewer])
            let unrelated = directory.appendingPathComponent("unrelated-owned-fixture.json")
            try Data("unrelated".utf8).write(to: unrelated)
            let before = try stamp(unrelated)
            let expected = WindowTabsSession(selectedTabIndex: 0, tabs: [TabStateSnapshot(currentModeRaw: UserDefaults.standard.lastAppMode.rawValue,
                viewerState: viewer, searchState: ReaderState(), authorState: ReaderState())])
            verifySession(ReaderStateManager.loadTabsSession(), expected, "partial legacy defaults")
            check("successful partial legacy cleaned", !fm.fileExists(atPath: directory.appendingPathComponent(filenames[0]).path))
            retained("unrelated file retained", unrelated, before)
        case "invalid-legacy":
            let corrupt = directory.appendingPathComponent(filenames[0])
            try Data("{invalid legacy JSON".utf8).write(to: corrupt)
            let before = try stamp(corrupt)
            check("invalid-only legacy returns nil", ReaderStateManager.loadTabsSession() == nil)
            retained("invalid-only legacy retained", corrupt, before)
            check("invalid-only legacy writes no new session", !fm.fileExists(atPath: destination.path))
        case "absent-session":
            check("absent session returns nil", ReaderStateManager.loadTabsSession() == nil)
            check("absent session creates no file", !fm.fileExists(atPath: destination.path))
        default: throw SetupError.invalid("Unknown case: \(mode)")
        }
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
}
'''

CASES = ["blocked-migration-retry", "successful-migration", "normal-save", "encoder-failure",
         "direct-write-blocker", "partial-legacy", "invalid-legacy", "absent-session"]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def declaration(text, marker):
    assert text.count(marker) == 1
    start = text.index(marker)
    first = text.index("{", start)
    depth = 1
    cursor = first + 1
    while depth:
        if text[cursor] == "{":
            depth += 1
        elif text[cursor] == "}":
            depth -= 1
        cursor += 1
    return text[start:cursor]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path, required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        raise SystemExit("Original AppKit model codecs require macOS")
    args.output.mkdir(parents=True, exist_ok=False)
    original = (args.repo / MANAGER).read_bytes()
    manager = original.decode()
    assert manager.count(LOOKUP) == 1 and ISOLATED_LOOKUP not in manager
    isolated = manager.replace(LOOKUP, ISOLATED_LOOKUP)
    assert isolated.replace(ISOLATED_LOOKUP, LOOKUP).encode() == original
    compiled = []
    for source in SOURCES:
        path = args.output / "original-source" / source
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(isolated.encode() if source == MANAGER else (args.repo / source).read_bytes())
        compiled.append(path)
    defaults = (args.repo / DEFAULTS).read_text()
    key = 'private let key = "LastAppMode"'
    assert defaults.count(key) == 1
    markers = ["    var lastAppMode: AppMode {", "    var textViewFontName: String {", "    enum TextViewKeys {"]
    declarations = {marker: declaration(defaults, marker) for marker in markers}
    defaults_copy = "import Foundation\n" + key + "\nextension UserDefaults {\n" + "\n\n".join(declarations.values()) + "\n}\n"
    for name, text in [("OriginalDefaultsDeclarations.swift", defaults_copy), ("HostBoundaries.swift", HOST_BOUNDARIES), ("MigrationControls.swift", DRIVER)]:
        path = args.output / name
        path.write_text(text)
        compiled.append(path)
    executable = args.output / "reader-migration-controls"
    command = [str(args.swiftc), "-j", "1", "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library",
               "-module-cache-path", str(args.output / "module-cache"), *map(str, compiled), "-o", str(executable)]
    started = time.time()
    build = subprocess.run(command, capture_output=True, text=True, timeout=120)
    (args.output / "compile.stdout").write_text(build.stdout)
    (args.output / "compile.stderr").write_text(build.stderr)
    result = {
        "started_at": started, "platform": platform.platform(), "compiler": str(args.swiftc),
        "compiler_binary_sha256": digest(args.swiftc.resolve().read_bytes()),
        "compiler_version": subprocess.run([str(args.swiftc), "--version"], capture_output=True, text=True, check=True).stdout,
        "compile_command": command, "compile_returncode": build.returncode,
        "source_sha256": {path: digest((args.repo / path).read_bytes()) for path in [*SOURCES, DEFAULTS]},
        "harness_sha256": digest(pathlib.Path(__file__).read_bytes()), "driver_sha256": digest(DRIVER.encode()),
        "compiled_manager_sha256": digest(isolated.encode()), "host_boundary_sha256": digest(HOST_BOUNDARIES.encode()),
        "defaults_declarations_sha256": {name: digest(value.encode()) for name, value in declarations.items()},
        "boundary": "21 complete original source files including the manager and all models/codecs; one reversible manager ApplicationSupport-root substitution. Three verbatim UserDefaults declarations plus original key. Uninvoked fail-fast AppDelegate/alert shells. No model, persistence, filesystem or codec double; no real session files or UserDefaults writes. Not App/UI acceptance.",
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
