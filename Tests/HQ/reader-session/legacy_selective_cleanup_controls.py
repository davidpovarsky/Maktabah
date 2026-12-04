#!/usr/bin/env python3
"""Actual original reader migration must retain every undecoded legacy path.

Reuses the accepted original source list, root isolation, defaults declarations
and rich-model assertions. All legacy paths and blockers are disposable. Real
permission failures are qualified as setup prerequisites, not assumed.
"""

import argparse
import json
import pathlib
import platform
import subprocess
import time

import reader_session_migration_controls as shared

SCENARIOS = r'''
    static let legacyModes: [AppMode] = [.viewer, .search, .narrator]
    static func legacyURL(_ index: Int) -> URL {
        directory.appendingPathComponent(filenames[index])
    }
    static func expectedSession(_ states: [ReaderState?]) -> WindowTabsSession {
        .init(selectedTabIndex: 0, tabs: [.init(
            currentModeRaw: UserDefaults.standard.lastAppMode.rawValue,
            viewerState: states[0] ?? ReaderState(),
            searchState: states[1] ?? ReaderState(),
            authorState: states[2] ?? ReaderState())])
    }
    static func decodedSession() -> WindowTabsSession? {
        guard let data = try? Data(contentsOf: destination) else { return nil }
        return try? JSONDecoder().decode(WindowTabsSession.self, from: data)
    }
    static func attributes(_ url: URL) -> [FileAttributeKey: Any]? {
        try? fm.attributesOfItem(atPath: url.path)
    }
    static func inode(_ url: URL) -> UInt64? {
        (attributes(url)?[.systemFileNumber] as? NSNumber)?.uint64Value
    }
    static func run() throws {
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        if mode == "all-decoded" {
            let states = (0..<3).map { Optional(richState(100 + $0)) }
            for index in 0..<3 { try encoded(states[index]!).write(to: legacyURL(index)) }
            let expected = expectedSession(states)
            check("all decoded states returned in memory", ReaderStateManager.loadTabsSession() == expected)
            verifySession(decodedSession(), expected, "all-decoded durable migration")
            for index in 0..<3 {
                check("decoded mode\(index) legacy file cleaned", !fm.fileExists(atPath: legacyURL(index).path))
            }
            return
        }

        let parts = mode.split(separator: "-")
        try require(parts.count == 2, "Expected fixture kind and mode index")
        guard let badIndex = Int(parts[1]), (0..<3).contains(badIndex) else {
            throw SetupError.invalid("Invalid legacy mode index")
        }
        let kind = String(parts[0])
        let validIndex = (badIndex + 1) % 3
        var states: [ReaderState?] = [nil, nil, nil]
        states[validIndex] = richState(200 + validIndex)
        try encoded(states[validIndex]!).write(to: legacyURL(validIndex))
        let validBefore = try stamp(legacyURL(validIndex))
        let bad = legacyURL(badIndex)
        var retainedURL = bad
        var directoryInode: UInt64?
        var retainedHandle: FileHandle?
        let originalBad: FileStamp
        if kind == "directory" {
            try fm.createDirectory(at: bad, withIntermediateDirectories: false)
            retainedURL = bad.appendingPathComponent("unrepresented-original.txt")
            try Data("Unreadable legacy container with original bytes: \(badIndex) אבג😀".utf8).write(to: retainedURL)
            originalBad = try stamp(retainedURL)
            directoryInode = inode(bad)
            try require(directoryInode != nil, "Directory fixture must have an inode")
            try require((try? Data(contentsOf: bad)) == nil, "Legacy directory must fail actual data read")
        } else if kind == "unreadable" {
            try require(getuid() != 0, "Unreadable regular-file case requires an ordinary user")
            try encoded(richState(700 + badIndex)).write(to: bad)
            originalBad = try stamp(bad)
            retainedHandle = try FileHandle(forReadingFrom: bad)
            try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: bad.path)
            try require((try? Data(contentsOf: bad)) == nil, "Mode-000 regular file must actually reject read")
            try require((attributes(bad)?[.posixPermissions] as? NSNumber)?.intValue == 0, "Permission blocker must be active")
        } else if kind == "undecodable" || kind == "blocked" {
            let bytes = Data("{\"currentPage\":\"unrecognized type\",\"retained\":\"mode \(badIndex) אבג😀\"}".utf8)
            try bytes.write(to: bad)
            originalBad = try stamp(bad)
            try require((try? JSONDecoder().decode(ReaderState.self, from: bytes)) == nil,
                        "Readable original bytes must fail the actual ReaderState decoder")
        } else {
            throw SetupError.invalid("Unknown fixture kind \(kind)")
        }
        defer {
            try? retainedHandle?.close()
            if kind == "unreadable", fm.fileExists(atPath: bad.path) {
                try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: bad.path)
            }
        }
        recordStamp("unrepresented.before", originalBad)
        observations["mode"] = String(badIndex)
        observations["kind"] = kind
        let expected = expectedSession(states)
        if kind == "blocked" {
            try fm.createDirectory(at: destination, withIntermediateDirectories: false)
            let sentinel = destination.appendingPathComponent("owned-write-blocker.txt")
            try Data("Disposable destination blocker".utf8).write(to: sentinel)
            let before = try stamp(sentinel)
            verifySession(ReaderStateManager.loadTabsSession(), expected, "failed mixed migration in memory")
            check("blocked migration has no durable session", decodedSession() == nil)
            retained("valid original after save failure", legacyURL(validIndex), validBefore)
            retained("undecodable original after save failure", bad, originalBad)
            retained("destination blocker", sentinel, before)
            try fm.removeItem(at: destination)
        }
        check("mixed migration returns represented state", ReaderStateManager.loadTabsSession() == expected)
        verifySession(decodedSession(), expected, "mixed durable migration")
        check("decoded original cleaned after durable save", !fm.fileExists(atPath: legacyURL(validIndex).path))
        if kind == "unreadable" {
            let stillPresent = fm.fileExists(atPath: bad.path)
            check("unreadable original path retained", stillPresent)
            check("unreadable original inode retained", inode(bad) == originalBad.inode)
            check("unreadable original permission retained", (attributes(bad)?[.posixPermissions] as? NSNumber)?.intValue == 0)
            try retainedHandle?.seek(toOffset: 0)
            let actual = try retainedHandle?.readToEnd()
            check("unreadable original bytes retained through held descriptor",
                  stillPresent && inode(bad) == originalBad.inode && actual == originalBad.data)
            observations["unreadable.after.inode"] = inode(bad).map { String($0) } ?? "absent"
            observations["unreadable.after.permission"] = (attributes(bad)?[.posixPermissions] as? NSNumber)?.stringValue ?? "absent"
        } else {
            retained("unrepresented original", retainedURL, originalBad)
            if kind == "directory" {
                check("unreadable original directory retained", (attributes(bad)?[.type] as? FileAttributeType) == .typeDirectory)
                check("unreadable original directory inode retained", inode(bad) == directoryInode)
            }
        }
        let durable = try stamp(destination)
        check("existing session reload keeps represented state", ReaderStateManager.loadTabsSession() == expected)
        retained("session reload does not rewrite", destination, durable)
        check("unrepresented path survives existing-session reload", fm.fileExists(atPath: bad.path))
    }
'''

CASES = [f"{kind}-{index}" for kind in ["undecodable", "directory", "unreadable", "blocked"]
         for index in range(3)] + ["all-decoded"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path, required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        raise SystemExit("Original AppKit model/codecs and permission controls require macOS")
    args.output.mkdir(parents=True, exist_ok=False)
    (args.output / "legacy_selective_cleanup_controls.py").write_bytes(pathlib.Path(__file__).read_bytes())
    (args.output / "reader_session_migration_controls.py").write_bytes(pathlib.Path(shared.__file__).read_bytes())
    original = (args.repo / shared.MANAGER).read_bytes()
    manager = original.decode()
    assert manager.count(shared.LOOKUP) == 1 and shared.ISOLATED_LOOKUP not in manager
    isolated = manager.replace(shared.LOOKUP, shared.ISOLATED_LOOKUP)
    assert isolated.replace(shared.ISOLATED_LOOKUP, shared.LOOKUP).encode() == original
    helpers = shared.DRIVER[shared.DRIVER.index("    static let fm ="):shared.DRIVER.index("    static func seedLegacy")]
    driver = (shared.DRIVER[:shared.DRIVER.index("@main")] + "@main @MainActor\nstruct LegacySelectiveCleanupControls {\n" +
              helpers + SCENARIOS + shared.declaration(shared.DRIVER, "    static func main() {") + "\n}\n")
    compiled = []
    for source in shared.SOURCES:
        path = args.output / "original-source" / source
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(isolated.encode() if source == shared.MANAGER else (args.repo / source).read_bytes())
        compiled.append(path)
    defaults = (args.repo / shared.DEFAULTS).read_text()
    key = 'private let key = "LastAppMode"'
    assert defaults.count(key) == 1
    markers = ["    var lastAppMode: AppMode {", "    var textViewFontName: String {", "    enum TextViewKeys {"]
    declarations = {marker: shared.declaration(defaults, marker) for marker in markers}
    defaults_copy = "import Foundation\n" + key + "\nextension UserDefaults {\n" + "\n\n".join(declarations.values()) + "\n}\n"
    for name, text in [("OriginalDefaultsDeclarations.swift", defaults_copy), ("HostBoundaries.swift", shared.HOST_BOUNDARIES),
                       ("LegacySelectiveCleanupControls.swift", driver)]:
        path = args.output / name
        path.write_text(text)
        compiled.append(path)
    executable = args.output / "legacy-selective-cleanup-controls"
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
        "source_sha256": {path: shared.digest((args.repo / path).read_bytes()) for path in [*shared.SOURCES, shared.DEFAULTS]},
        "harness_sha256": shared.digest(pathlib.Path(__file__).read_bytes()),
        "shared_harness_sha256": shared.digest(pathlib.Path(shared.__file__).read_bytes()),
        "driver_sha256": shared.digest(driver.encode()), "compiled_manager_sha256": shared.digest(isolated.encode()),
        "host_boundary_sha256": shared.digest(shared.HOST_BOUNDARIES.encode()),
        "defaults_declarations_sha256": {name: shared.digest(value.encode()) for name, value in declarations.items()},
        "boundary": "21 complete original manager/model/codec sources; sole reversible ApplicationSupport-root substitution; three verbatim defaults declarations/key. Existing unused AppDelegate/alert shells fail fast. Real disposable files, directories, held file descriptors and mode-000 read rejection; actual JSON and attributed-string codecs, no model/reader/filesystem/persistence doubles. Unreadable-file bytes are verified through a pre-opened descriptor only after original path/inode identity checks; permission zero is checked before test teardown restores fixture readability. No UI/App/iOS/native-campaign acceptance.",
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
