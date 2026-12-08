#!/usr/bin/env python3
"""Original iOS future-schema preservation against disposable macOS files.

Only the original manager's ApplicationSupport-root expression is substituted,
reversibly. One appended same-file accessor exposes the existing private writer
for its original public error callback and locked revision snapshot. All
persistence, migration, models and codecs remain complete original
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
WRITER_OBSERVATION = '\nextension iOSReaderSessionManager {\n    var schemaControlsWriter: SerializedSessionWriter { sessionWriter }\n}\n'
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

final class FailureLog: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [UInt64: String] = [:]
    func record(_ revision: UInt64, _ error: Error) {
        lock.lock()
        values[revision] = (error as NSError).domain + ":" + String((error as NSError).code)
            + ":" + error.localizedDescription
        lock.unlock()
    }
    func error(for revision: UInt64) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return values[revision]
    }
}

@main @MainActor
struct IOSSessionSchemaControls {
    static let fm = FileManager.default
    static let failures = FailureLog()
    static var checks: [Check] = []
    static var observations: [String: String] = [:]
    static var root: URL { URL(fileURLWithPath: CommandLine.arguments[1]) }
    static var mode: String { CommandLine.arguments[2] }
    static var directory: URL { root.appendingPathComponent("Maktabah/States", isDirectory: true) }
    static var destination: URL { directory.appendingPathComponent("ios_reader_session.json") }
    static var legacy: URL { directory.appendingPathComponent("viewer_state.json") }
    static var manager: iOSReaderSessionManager { .shared }
    static var writer: SerializedSessionWriter { manager.schemaControlsWriter }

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
    static func currentSession(empty: Bool = false) -> iOSReaderSession {
        let locator = TextLocator(backend: .sefariaEmbedded, workKey: "Exodus",
                                  position: .canonicalRef("Exodus 2:3"))
        let tab = iOSReaderTabSession(id: UUID(uuidString: "AF85C1A1-8314-42AD-A6F9-3EA7F19D5C4A")!,
            bookId: 991, bookTitle: "שמות😀", backendLocator: locator, contentId: 997, locator: locator,
            page: 3, part: 2, scrollPosition: CGPoint(x: 2, y: 250), selectedRange: NSRange(location: 3, length: 11),
            expandedNodeIDs: [1, 4, 9], sidebarScrollPosition: CGPoint(x: 1, y: 50), isSidebarCollapsed: false,
            searchText: "מֹשֶׁה", searchModeRaw: 3, nearDistance: 5, highlightTerms: ["מֹשֶׁה", "😀"],
            studyLayout: .init(mode: .parallel, activeSourceLocator: locator),
            selectedTextVersion: .init(title: "מהדורת הבדיקה", language: "he"))
        return .init(savedAt: Date(timeIntervalSince1970: 1_700_001_234),
            activeTabId: empty ? nil : tab.id, selectedTabModeRaw: AppMode.viewer.rawValue,
            tabs: empty ? [] : [tab], backend: BackendID.sefariaEmbedded.rawValue)
    }
    static func legacyState() -> ReaderState {
        let locator = TextLocator(backend: .otzaria, workKey: "571", position: .legacyLine(27))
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
    static func makeLegacy() throws -> FileStamp {
        try encoded(legacyState()).write(to: legacy)
        let value = try stamp(legacy)
        record("legacy.before", value)
        return value
    }
    static func futureData(incompatible: Bool, maxVersion: Bool = false) throws -> Data {
        var session = currentSession()
        session.schemaVersion = maxVersion ? Int.max : iOSReaderSession.currentSchemaVersion + 7
        var object = try JSONSerialization.jsonObject(with: encoded(session)) as! [String: Any]
        object["futureOwner"] = ["unmodeled": "מידע עתידי😀", "preserve": [1, 2, 3]]
        if incompatible {
            object["tabs"] = ["futureTabCollection": ["keep": "אל תמחק"]]
            object["savedAt"] = "future-date-format"
        }
        return try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
    }
    static func awaitRevision(_ revision: UInt64) -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + 3
        while ProcessInfo.processInfo.systemUptime < deadline {
            if writer.currentRevisions.committed >= revision || failures.error(for: revision) != nil { return true }
            Thread.sleep(forTimeInterval: 0.005)
        }
        return false
    }
    static func save(_ session: iOSReaderSession, delayed: Bool) -> UInt64 {
        if delayed {
            manager.scheduleSaveSession(session, debounceInterval: 0.02)
            let revision = writer.currentRevisions.current
            check("scheduled producer reached commit or original error callback", awaitRevision(revision))
            return revision
        }
        manager.saveSessionImmediately(session)
        return writer.currentRevisions.current
    }
    static func recordRevision(_ revision: UInt64, label: String = "refusal") {
        let revisions = writer.currentRevisions
        observations[label + ".assignedRevision"] = String(revision)
        observations[label + ".currentRevision"] = String(revisions.current)
        observations[label + ".committedRevision"] = String(revisions.committed)
        observations[label + ".originalDelayedError"] = failures.error(for: revision) ?? "none"
    }
    static func checkAccepted(_ expected: iOSReaderSession, revision: UInt64) throws {
        let actual = try JSONDecoder().decode(iOSReaderSession.self, from: Data(contentsOf: destination))
        check("complete current model durably stored", actual == expected)
        check("original loader returns stored model", manager.loadSession() == expected)
        check("original revision committed", writer.currentRevisions.committed == revision)
        check("no delayed failure for accepted revision", failures.error(for: revision) == nil)
        recordRevision(revision, label: "accepted")
    }
    static func run() throws {
        try require(!fm.fileExists(atPath: root.path), "Fixture root must be new")
        try require(geteuid() != 0, "Real unreadable-file control requires a nonroot process")
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let failureLog = failures
        writer.onDelayedWriteError = { revision, error in failureLog.record(revision, error) }
        if mode.hasPrefix("load-future-") {
            let noLegacy = mode.hasSuffix("no-legacy")
            let legacyBefore = noLegacy ? nil : try makeLegacy()
            let data = try futureData(incompatible: mode.contains("incompatible"), maxVersion: mode.contains("max-version"))
            try data.write(to: destination)
            let before = try stamp(destination)
            record("future.before", before)
            check("future session is not decoded or migrated", manager.loadSession() == nil)
            retained("future after load", destination, before)
            check("load did not invoke migration writer", writer.currentRevisions.current == 0)
            check("repeat load continues to preserve unsupported state", manager.loadSession() == nil)
            retained("future after repeat load", destination, before)
            if let legacyBefore { retained("unused legacy", legacy, legacyBefore) }
        } else if mode.hasPrefix("save-future-") || mode.hasPrefix("late-future-") {
            let late = mode.hasPrefix("late-")
            let delayed = late || mode.contains("delayed")
            let legacyBefore = try makeLegacy()
            let future = try futureData(incompatible: mode.contains("incompatible"))
            var revision: UInt64
            if late {
                try encoded(currentSession()).write(to: destination)
                manager.scheduleSaveSession(currentSession(empty: true), debounceInterval: 0.35)
                revision = writer.currentRevisions.current
                let start = ProcessInfo.processInfo.systemUptime
                try future.write(to: destination, options: .atomic)
                observations["arrivalSecondsAfterSchedule"] = String(ProcessInfo.processInfo.systemUptime - start)
                try require(writer.currentRevisions.committed == 0, "Queued producer completed before future fixture arrived")
            } else {
                try future.write(to: destination)
                revision = 0
            }
            let before = try stamp(destination)
            record("future.before", before)
            if late {
                check("scheduled producer reached commit or original error callback", awaitRevision(revision))
            } else {
                revision = save(currentSession(empty: true), delayed: delayed)
            }
            retained("future after save", destination, before)
            retained("legacy after refused save", legacy, legacyBefore)
            check("refused save has a recorded revision", revision == 1 && writer.currentRevisions.current == revision)
            check("refused save was not committed", writer.currentRevisions.committed == 0)
            if delayed { check("original delayed failure is observable", failures.error(for: revision) != nil) }
            recordRevision(revision)
            // A later external current file can be saved normally; refusal does not poison the original queue.
            try encoded(currentSession()).write(to: destination, options: .atomic)
            let retry = save(currentSession(empty: true), delayed: delayed)
            try checkAccepted(currentSession(empty: true), revision: retry)
        } else if mode.hasPrefix("save-unreadable-") {
            try encoded(currentSession()).write(to: destination)
            let before = try stamp(destination)
            record("unreadable.before", before)
            try fm.setAttributes([.posixPermissions: 0o000], ofItemAtPath: destination.path)
            defer { try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path) }
            do {
                _ = try Data(contentsOf: destination)
                throw SetupError.invalid("Unreadable fixture was still readable")
            } catch let setup as SetupError { throw setup }
            catch { observations["verifiedReadError"] = String(describing: error) }
            let delayed = mode.hasSuffix("delayed")
            let revision = save(currentSession(empty: true), delayed: delayed)
            check("unreadable target is not acknowledged as committed", writer.currentRevisions.committed == 0)
            if delayed { check("unreadable delayed error is observable", failures.error(for: revision) != nil) }
            recordRevision(revision)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
            retained("unreadable target after save", destination, before)
            let retry = save(currentSession(empty: true), delayed: delayed)
            try checkAccepted(currentSession(empty: true), revision: retry)
        } else if mode.hasPrefix("legacy-") {
            let legacyBefore = try makeLegacy()
            if mode == "legacy-malformed-current" {
                try Data("{undecodable current".utf8).write(to: destination)
            } else if mode == "legacy-malformed-header" {
                try Data(#"{"schemaVersion":"future-string","tabs":{}}"#.utf8).write(to: destination)
            } else if mode == "legacy-current-incompatible" {
                try Data(#"{"schemaVersion":1,"tabs":{}}"#.utf8).write(to: destination)
            }
            guard let migrated = manager.loadSession(), let tab = migrated.tabs.first else {
                throw SetupError.invalid("Original legacy fallback did not yield a tab")
            }
            check("legacy retains original schema", migrated.schemaVersion == iOSReaderSession.currentSchemaVersion)
            check("legacy retains original identity", migrated.tabs.count == 1 && tab.bookId == 571 && migrated.activeTabId == tab.id)
            check("legacy retains selection and locator", tab.selectedRange == legacyState().selectedRange && tab.locator == legacyState().currentLocator)
            check("legacy retains study and edition", tab.studyLayout == legacyState().studyLayout?.normalized(for: legacyState().currentLocator) && tab.selectedTextVersion == legacyState().selectedTextVersion)
            check("legacy remains durably represented", try JSONDecoder().decode(iOSReaderSession.self, from: Data(contentsOf: destination)) == migrated)
            retained("legacy bytes", legacy, legacyBefore)
        } else if mode == "current-empty-load" || mode == "current-nonempty-load" || mode == "older-compatible-load" {
            let legacyBefore = try makeLegacy()
            var current = currentSession(empty: mode == "current-empty-load")
            if mode == "older-compatible-load" { current.schemaVersion = 0 }
            try encoded(current).write(to: destination)
            let before = try stamp(destination)
            check("complete compatible state loads", manager.loadSession() == current)
            check("compatible read does not invoke writer", writer.currentRevisions.current == 0)
            retained("compatible current", destination, before)
            retained("unused legacy", legacy, legacyBefore)
        } else if mode.hasPrefix("save-current-") || mode.hasPrefix("save-malformed-") || mode == "save-missing-immediate" {
            if mode.hasPrefix("save-current-") { try encoded(currentSession()).write(to: destination) }
            if mode.hasPrefix("save-malformed-") { try Data("{invalid existing".utf8).write(to: destination) }
            let expected = currentSession(empty: !mode.hasSuffix("rich"))
            let revision = save(expected, delayed: mode.hasSuffix("delayed"))
            try checkAccepted(expected, revision: revision)
        } else if mode == "malformed-both-retained" {
            try Data("{invalid current".utf8).write(to: destination)
            try Data("{invalid legacy".utf8).write(to: legacy)
            let before = try stamp(destination), legacyBefore = try stamp(legacy)
            check("malformed pair still returns nil", manager.loadSession() == nil)
            retained("malformed current", destination, before)
            retained("malformed legacy", legacy, legacyBefore)
        } else if mode == "explicit-clear-future" {
            try futureData(incompatible: true).write(to: destination)
            let legacyBefore = try makeLegacy()
            manager.clearSession()
            check("explicit original clear still removes future session", !fm.fileExists(atPath: destination.path))
            check("explicit clear commits original revision", writer.currentRevisions.current == 1 && writer.currentRevisions.committed == 1)
            retained("clear leaves legacy untouched", legacy, legacyBefore)
        } else { throw SetupError.invalid("Unknown fixture") }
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
CASES = ['load-future-compatible', 'load-future-incompatible', 'load-future-compatible-no-legacy', 'load-future-max-version', 'save-future-immediate-compatible', 'save-future-immediate-incompatible', 'save-future-delayed-compatible', 'save-future-delayed-incompatible', 'late-future-compatible', 'late-future-incompatible', 'save-unreadable-immediate', 'save-unreadable-delayed', 'legacy-missing-current', 'legacy-malformed-current', 'legacy-malformed-header', 'legacy-current-incompatible', 'current-empty-load', 'current-nonempty-load', 'older-compatible-load', 'save-current-immediate', 'save-current-delayed', 'save-current-rich', 'save-malformed-immediate', 'save-malformed-delayed', 'save-missing-immediate', 'malformed-both-retained', 'explicit-clear-future']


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
    isolated += WRITER_OBSERVATION
    assert isolated.endswith(WRITER_OBSERVATION)
    assert isolated[:-len(WRITER_OBSERVATION)].replace(ISOLATED_LOOKUP, LOOKUP).encode() == original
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
                          ("HostBoundary.swift", HOST_BOUNDARY), ("SessionSchemaControls.swift", DRIVER)]:
        path = args.output / name
        path.write_text(content)
        compiled.append(path)
    executable = args.output / "ios-session-schema-controls"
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
        "writer_observation_sha256": digest(WRITER_OBSERVATION.encode()),
        "defaults_declarations_sha256": {k: digest(v.encode()) for k, v in declarations.items()},
        "boundary": "23 complete original source files including iOS manager, serialized writer, models and codecs. One reversible ApplicationSupport-root substitution and appended writer observation accessor only (original error callback and locked currentRevisions). Two verbatim original font-default declarations and unused fail-fast alert shell. Newly created isolated files only; no persistence/model/filesystem doubles, actual app session, defaults writes, navigation, UI or provider execution.",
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
