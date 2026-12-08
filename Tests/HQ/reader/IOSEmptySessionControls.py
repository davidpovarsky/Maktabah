#!/usr/bin/env python3
"""Original iOS session manager/writer/models against disposable macOS files.

Only the original manager's ApplicationSupport-root expression is substituted,
reversibly. All persistence, migration, models and codecs remain complete original
source. Two original font-default declarations satisfy the full text utility;
an unused alert host fails immediately if entered. No real session/default writes,
navigation/UI lifecycle, application launch or provider acceptance is exercised.
"""
import argparse
import hashlib
import json
import pathlib
import platform
import subprocess
import time

MANAGER = "Source/UI/iOS/Managers/iOSReaderSessionManager.swift"
DEFAULTS = "Source/Core/Configuration/UserDefaults.swift"
SOURCES = [
    MANAGER,
    "Source/ChavrusaText/Navigation/SerializedSessionWriter.swift",
    "Source/ChavrusaText/Navigation/BackendSessionIntegrityRepair.swift",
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
HOST_BOUNDARY = r'''import AppKit
@MainActor class ReusableFunc {
    static func showAlert(title: String, message: String) {
        preconditionFailure("Unused original copy/alert host was entered")
    }
}
'''
DRIVER = r'''import Foundation
import CryptoKit
import Darwin

struct Check: Codable { let name: String; let passed: Bool; let detail: String }
struct Evidence: Codable {
    let mode: String
    let checks: [Check]
    let observations: [String: String]
    let setupError: String?
}
struct FileStamp { let data: Data; let inode: UInt64 }
enum SetupError: Error { case invalid(String) }

@main @MainActor
struct IOSEmptySessionControls {
    static let fm = FileManager.default
    static var checks: [Check] = []
    static var observations: [String: String] = [:]
    static var root: URL { URL(fileURLWithPath: CommandLine.arguments[1]) }
    static var mode: String { CommandLine.arguments[2] }
    static var directory: URL { root.appendingPathComponent("Maktabah/States", isDirectory: true) }
    static var destination: URL { directory.appendingPathComponent("ios_reader_session.json") }
    static var legacy: URL { directory.appendingPathComponent("viewer_state.json") }
    static var manager: iOSReaderSessionManager { .shared }

    static func check(_ name: String, _ value: Bool, _ detail: String = "") {
        checks.append(.init(name: name, passed: value, detail: detail))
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
            throw SetupError.invalid("Missing original filesystem inode")
        }
        return .init(data: try Data(contentsOf: url), inode: inode.uint64Value)
    }
    static func record(_ label: String, _ value: FileStamp) {
        observations[label + ".sha256"] = SHA256.hash(data: value.data).map { String(format: "%02x", $0) }.joined()
        observations[label + ".inode"] = String(value.inode)
    }
    static func retained(_ label: String, _ url: URL, _ before: FileStamp) {
        let after = try? stamp(url)
        check(label + " bytes retained", after?.data == before.data)
        check(label + " inode retained", after?.inode == before.inode)
        if let after { record(label + ".after", after) }
    }
    static func richState(_ backend: BackendID) -> ReaderState {
        let locator = TextLocator(backend: backend, workKey: backend == .otzaria ? "571" : "Genesis",
            position: backend == .otzaria ? .legacyLine(27) : .canonicalRef("Genesis 1:3"))
        var state = ReaderState()
        state.currentBook = BooksData(id: 571, book: "בראשית מקור😀", archive: 7, muallif: 11,
                                     bithoqoh: "מידע", info: "פרטים", backendLocator: locator)
        state.currentLocator = locator
        state.currentID = 273
        state.currentPage = 12
        state.currentPart = 2
        state.scrollPosition = CGPoint(x: 2.5, y: 913.25)
        state.selectedRange = NSRange(location: 19, length: 11)
        state.expandedNodeIDs = [11, 17, 31]
        state.sidebarScrollPosition = CGPoint(x: 0, y: 215.5)
        state.isSidebarCollapsed = true
        state.searchQuery = "בְּרֵאשִׁית😀"
        state.searchModeRaw = 2
        state.searchNearDistance = 7
        state.studyLayout = .init(mode: .parallel, activeSourceLocator: locator)
        state.selectedTextVersion = .init(title: "מהדורה מקורית", language: "he")
        return state
    }
    static func emptySession(_ backend: BackendID = .sefaria) -> iOSReaderSession {
        .init(schemaVersion: iOSReaderSession.currentSchemaVersion,
              savedAt: Date(timeIntervalSince1970: 1_700_001_234), activeTabId: nil,
              selectedTabModeRaw: AppMode.search.rawValue, tabs: [], backend: backend.rawValue)
    }
    static func checkMigration(_ session: iOSReaderSession, state: ReaderState) {
        check("legacy migration has one tab", session.tabs.count == 1)
        guard let tab = session.tabs.first else { return }
        check("legacy active identity", session.activeTabId == tab.id)
        check("legacy schema and mode", session.schemaVersion == iOSReaderSession.currentSchemaVersion
              && session.selectedTabModeRaw == AppMode.viewer.rawValue)
        check("legacy book identity", tab.bookId == 571 && tab.bookTitle == state.currentBook?.title)
        check("legacy backend and exact locator", tab.backendLocator == state.currentBook?.backendLocator
              && tab.locator == state.currentLocator)
        check("legacy content page and part", tab.contentId == 273 && tab.page == 12 && tab.part == 2)
        check("legacy selection and viewport", tab.selectedRange == NSRange(location: 19, length: 11)
              && tab.scrollPosition == CGPoint(x: 2.5, y: 913.25))
        check("legacy sidebar", tab.expandedNodeIDs == [11, 17, 31]
              && tab.sidebarScrollPosition == CGPoint(x: 0, y: 215.5) && tab.isSidebarCollapsed == true)
        check("legacy search", tab.searchText == "בְּרֵאשִׁית😀" && tab.searchModeRaw == 2
              && tab.nearDistance == 7 && tab.highlightTerms == nil)
        check("legacy study layout", tab.studyLayout == state.studyLayout?.normalized(for: state.currentLocator))
        check("legacy selected edition", tab.selectedTextVersion == state.selectedTextVersion)
    }
    static func checkCurrent(_ expected: iOSReaderSession, before: FileStamp) {
        let loaded = manager.loadSession()
        check("valid current session returned", loaded != nil)
        check("complete current session retained", loaded == expected)
        check("current empty decision retained", loaded?.tabs.isEmpty == expected.tabs.isEmpty)
        check("current metadata retained", loaded?.schemaVersion == expected.schemaVersion
              && loaded?.savedAt == expected.savedAt && loaded?.activeTabId == expected.activeTabId
              && loaded?.selectedTabModeRaw == expected.selectedTabModeRaw && loaded?.backend == expected.backend)
        retained("current session read", destination, before)
        let repeated = manager.loadSession()
        check("second load preserves current state", repeated == expected)
        retained("second current session read", destination, before)
    }
    static func run() throws {
        try require(!fm.fileExists(atPath: root.path), "Fixture root must be new")
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        switch mode {
        case "migration-close-otzaria", "migration-close-sefaria", "migration-close-embedded":
            let backend: BackendID = mode.hasSuffix("otzaria") ? .otzaria
                : mode.hasSuffix("embedded") ? .sefariaEmbedded : .sefaria
            let state = richState(backend)
            try encoded(state).write(to: legacy)
            let oldLegacy = try stamp(legacy)
            record("legacy.before", oldLegacy)
            guard let migrated = manager.loadSession() else { throw SetupError.invalid("Original migration failed") }
            checkMigration(migrated, state: state)
            let durable = try JSONDecoder().decode(iOSReaderSession.self, from: Data(contentsOf: destination))
            check("original migration durably saved", durable == migrated)
            retained("legacy after migration", legacy, oldLegacy)
            var closed = migrated
            closed.tabs = []
            closed.activeTabId = nil
            closed.savedAt = Date(timeIntervalSince1970: 1_700_001_234)
            closed.backend = backend.rawValue
            manager.saveSessionImmediately(closed)
            let empty = try stamp(destination)
            try require(try JSONDecoder().decode(iOSReaderSession.self, from: empty.data) == closed,
                        "Original writer did not save empty state")
            record("empty.before", empty)
            checkCurrent(closed, before: empty)
            retained("legacy after empty reload", legacy, oldLegacy)
        case "empty-no-legacy", "empty-invalid-legacy", "empty-directory-legacy":
            var legacyStamp: FileStamp?
            var directoryInode: NSNumber?
            let marker = legacy.appendingPathComponent("preserved-original")
            if mode == "empty-invalid-legacy" {
                try Data("{undecodable retained legacy".utf8).write(to: legacy)
                legacyStamp = try stamp(legacy)
            } else if mode == "empty-directory-legacy" {
                try fm.createDirectory(at: legacy, withIntermediateDirectories: false)
                try Data("original bytes".utf8).write(to: marker)
                legacyStamp = try stamp(marker)
                directoryInode = try fm.attributesOfItem(atPath: legacy.path)[.systemFileNumber] as? NSNumber
            }
            let empty = emptySession()
            manager.saveSessionImmediately(empty)
            let current = try stamp(destination)
            record("empty.before", current)
            checkCurrent(empty, before: current)
            if let legacyStamp {
                retained("unreadable legacy untouched", mode == "empty-directory-legacy" ? marker : legacy, legacyStamp)
            }
            if mode == "empty-directory-legacy" {
                let after = try fm.attributesOfItem(atPath: legacy.path)[.systemFileNumber] as? NSNumber
                check("legacy directory inode retained", after == directoryInode)
            }
        case "nonempty-current-wins":
            let legacyState = richState(.otzaria)
            try encoded(legacyState).write(to: legacy)
            let oldLegacy = try stamp(legacy)
            let locator = TextLocator(backend: .sefariaEmbedded, workKey: "Exodus", position: .canonicalRef("Exodus 2:3"))
            let tab = iOSReaderTabSession(id: UUID(uuidString: "AF85C1A1-8314-42AD-A6F9-3EA7F19D5C4A")!,
                bookId: 991, bookTitle: "שמות", backendLocator: locator, contentId: 997, locator: locator,
                page: 3, part: 2, scrollPosition: CGPoint(x: 2, y: 250), selectedRange: NSRange(location: 3, length: 11),
                expandedNodeIDs: [1, 4, 9], sidebarScrollPosition: CGPoint(x: 1, y: 50), isSidebarCollapsed: false,
                searchText: "מֹשֶׁה", searchModeRaw: 3, nearDistance: 5, highlightTerms: ["מֹשֶׁה", "😀"],
                studyLayout: .init(mode: .parallel, activeSourceLocator: locator),
                selectedTextVersion: .init(title: "מהדורת הבדיקה", language: "he"))
            let current = iOSReaderSession(savedAt: Date(timeIntervalSince1970: 1_700_001_234),
                activeTabId: tab.id, selectedTabModeRaw: AppMode.viewer.rawValue, tabs: [tab], backend: BackendID.sefariaEmbedded.rawValue)
            manager.saveSessionImmediately(current)
            let before = try stamp(destination)
            checkCurrent(current, before: before)
            retained("foreign legacy not substituted", legacy, oldLegacy)
        case "malformed-current-valid-legacy":
            try Data("{invalid current session".utf8).write(to: destination)
            let state = richState(.sefaria)
            try encoded(state).write(to: legacy)
            let oldLegacy = try stamp(legacy)
            guard let restored = manager.loadSession() else { throw SetupError.invalid("Original malformed fallback failed") }
            checkMigration(restored, state: state)
            check("fallback originally persisted", try JSONDecoder().decode(iOSReaderSession.self,
                  from: Data(contentsOf: destination)) == restored)
            retained("fallback legacy retained", legacy, oldLegacy)
        case "malformed-both":
            try Data("{invalid current".utf8).write(to: destination)
            try Data("{invalid legacy".utf8).write(to: legacy)
            let current = try stamp(destination), oldLegacy = try stamp(legacy)
            check("invalid pair returns nil", manager.loadSession() == nil)
            retained("invalid current retained", destination, current)
            retained("invalid legacy retained", legacy, oldLegacy)
        case "absent-both":
            check("absent pair returns nil", manager.loadSession() == nil)
            check("absent current remains absent", !fm.fileExists(atPath: destination.path))
            check("absent legacy remains absent", !fm.fileExists(atPath: legacy.path))
        default: throw SetupError.invalid("Unknown case")
        }
        let leftovers = try fm.contentsOfDirectory(atPath: directory.path).filter { $0.hasPrefix(".session_") }
        check("original writer leaves no temporary files", leftovers.isEmpty, leftovers.joined(separator: ","))
    }
    static func main() {
        var setupError: String?
        do { try run() } catch { setupError = String(describing: error) }
        let result = Evidence(mode: mode, checks: checks, observations: observations, setupError: setupError)
        do { try encoded(result).write(to: URL(fileURLWithPath: CommandLine.arguments[3])) }
        catch { print("Evidence write failure: \(error)"); exit(2) }
        let failed = checks.filter { !$0.passed }.count
        print("\(mode): \(checks.count-failed) PASS / \(failed) FAIL; setup=\(setupError ?? "none")")
        exit(failed == 0 && setupError == nil ? 0 : 1)
    }
}
'''
CASES = ["migration-close-otzaria", "migration-close-sefaria", "migration-close-embedded",
         "empty-no-legacy", "empty-invalid-legacy", "empty-directory-legacy",
         "nonempty-current-wins", "malformed-current-valid-legacy", "malformed-both", "absent-both"]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def declaration(text, marker):
    assert text.count(marker) == 1
    start = text.index(marker)
    cursor = text.index("{", start) + 1
    depth = 1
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
    args.swiftc = args.swiftc.absolute()  # Preserve swiftc argv[0], not the swift-driver symlink target.
    args.output.mkdir(parents=True, exist_ok=False)
    inputs = {p: digest((args.repo / p).read_bytes()) for p in [*SOURCES, DEFAULTS]}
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
    markers = ["    var textViewFontName: String {", "    enum TextViewKeys {"]
    declarations = {m: declaration(defaults, m) for m in markers}
    defaults_copy = "import Foundation\nextension UserDefaults {\n" + "\n\n".join(declarations.values()) + "\n}\n"
    for name, content in [("OriginalDefaultsDeclarations.swift", defaults_copy),
                          ("HostBoundary.swift", HOST_BOUNDARY), ("EmptySessionControls.swift", DRIVER)]:
        path = args.output / name
        path.write_text(content)
        compiled.append(path)
    executable = args.output / "ios-empty-session-controls"
    command = [str(args.swiftc), "-j", "1", "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library",
               "-module-cache-path", str(args.output / "module-cache"), *map(str, compiled), "-o", str(executable)]
    started = time.time()
    (args.output / "INPUTS.json").write_text(json.dumps(inputs, indent=2) + "\n")
    build = subprocess.run(command, capture_output=True, text=True, timeout=120)
    (args.output / "compile.stdout").write_text(build.stdout)
    (args.output / "compile.stderr").write_text(build.stderr)
    result = {
        "started_at": started, "platform": platform.platform(), "compiler": str(args.swiftc),
        "compiler_binary_sha256": digest(args.swiftc.read_bytes()),
        "compiler_version": subprocess.run([str(args.swiftc), "--version"], capture_output=True, text=True, check=True).stdout,
        "compile_command": command, "compile_returncode": build.returncode, "source_sha256": inputs,
        "harness_sha256": digest(pathlib.Path(__file__).read_bytes()), "driver_sha256": digest(DRIVER.encode()),
        "compiled_manager_sha256": digest(isolated.encode()), "host_boundary_sha256": digest(HOST_BOUNDARY.encode()),
        "defaults_declarations_sha256": {k: digest(v.encode()) for k, v in declarations.items()},
        "boundary": "23 complete original source files including iOS manager, serialized writer, models and codecs. One reversible ApplicationSupport-root substitution. Two verbatim original font-default declarations and unused fail-fast alert shell. Newly created isolated files only; no persistence/model/filesystem doubles, actual app session, defaults writes, navigation, UI or provider execution.",
        "cases": [], "passed": 0, "failed": 0, "setup_errors": [],
    }
    if build.returncode == 0:
        for mode in CASES:
            fixture, evidence = args.output / "fixtures" / mode, args.output / (mode + ".json")
            run = subprocess.run([str(executable), str(fixture), mode, str(evidence)], capture_output=True, text=True, timeout=20)
            (args.output / (mode + ".stdout")).write_text(run.stdout)
            (args.output / (mode + ".stderr")).write_text(run.stderr)
            item = json.loads(evidence.read_text()) if evidence.exists() else {"mode": mode, "checks": [], "setupError": "No child evidence"}
            item["exit_code"] = run.returncode
            result["cases"].append(item)
            result["passed"] += sum(c["passed"] for c in item["checks"])
            result["failed"] += sum(not c["passed"] for c in item["checks"])
            if item.get("setupError"):
                result["setup_errors"].append({"mode": mode, "error": item["setupError"]})
    after = {p: digest((args.repo / p).read_bytes()) for p in inputs}
    result["source_after_sha256"] = after
    result["inputs_unchanged"] = after == inputs
    result["finished_at"] = time.time()
    (args.output / "RESULT.json").write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
    print(json.dumps({k: result[k] for k in ["compile_returncode", "passed", "failed", "setup_errors", "inputs_unchanged", "finished_at"]}))
    success = (build.returncode == 0 and result["failed"] == 0 and not result["setup_errors"]
               and len(result["cases"]) == len(CASES) and all(c["exit_code"] == 0 for c in result["cases"])
               and result["inputs_unchanged"])
    raise SystemExit(0 if success else 1)


if __name__ == "__main__":
    main()
