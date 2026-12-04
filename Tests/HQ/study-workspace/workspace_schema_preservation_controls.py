#!/usr/bin/env python3
"""Real-file schema-preservation regression over the unchanged workspace models.

Compiles six complete production sources with no model or persistence doubles.
This is a Foundation filesystem contract; it does not claim UIKit or full-app
acceptance. The output directory must not exist, so an invocation cannot hide
or overwrite a previous result.
"""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

SOURCES = [
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift",
    "Source/ChavrusaText/Navigation/BackendSessionIntegrityRepair.swift",
    "Source/ChavrusaText/StudyWorkspace/StudyWorkspaceModels.swift",
    "Source/ChavrusaText/StudyWorkspace/StudyWorkspacePersistence.swift",
]

SWIFT = r'''
import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

private struct FileStamp: Codable, Equatable {
    let data: Data?
    let device: UInt64?
    let inode: UInt64?

    init(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else {
            data = nil; device = nil; inode = nil
            return
        }
        data = try Data(contentsOf: url)
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let deviceNumber = attributes[.systemNumber] as? NSNumber,
              let inodeNumber = attributes[.systemFileNumber] as? NSNumber else {
            throw NSError(domain: "WorkspaceSchemaControls", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Filesystem identity unavailable"])
        }
        device = deviceNumber.uint64Value
        inode = inodeNumber.uint64Value
    }
}

private struct FilePair: Codable, Equatable {
    let primary: FileStamp
    let backup: FileStamp

    init(_ persistence: StudyWorkspacePersistence) throws {
        primary = try FileStamp(persistence.url)
        backup = try FileStamp(persistence.backupURL)
    }
}

private struct Observation: Codable {
    let name: String
    let outcome: String
    let before: FilePair
    let after: FilePair
}

private struct Controls {
    let root: URL
    var passed = 0
    var failed = 0
    var observations: [Observation] = []

    mutating func check(_ condition: Bool, _ label: String) {
        if condition { passed += 1; print("PASS \(label)") }
        else { failed += 1; print("FAIL \(label)") }
    }

    func fixture(_ name: String, primary: Data?, backup: Data?) throws -> StudyWorkspacePersistence {
        let directory = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let persistence = StudyWorkspacePersistence(url: directory.appendingPathComponent("workspace.json"))
        if let primary { try primary.write(to: persistence.url) }
        if let backup { try backup.write(to: persistence.backupURL) }
        return persistence
    }

    func outcome(_ operation: () throws -> Void) -> String {
        do { try operation(); return "success" }
        catch StudyWorkspaceError.unsupportedVersion { return "unsupportedVersion" }
        catch { return "error: \(error)" }
    }

    mutating func unchanged(_ before: FilePair, _ after: FilePair, _ name: String) {
        check(before.primary.data == after.primary.data, "\(name): primary bytes preserved")
        check(before.backup.data == after.backup.data, "\(name): backup bytes preserved")
        check(before.primary.device == after.primary.device && before.primary.inode == after.primary.inode,
              "\(name): primary inode/existence preserved")
        check(before.backup.device == after.backup.device && before.backup.inode == after.backup.inode,
              "\(name): backup inode/existence preserved")
    }

    mutating func rejects(_ persistence: StudyWorkspacePersistence, _ label: String,
                         operation: () throws -> Void) throws {
        let before = try FilePair(persistence)
        let result = outcome(operation)
        let after = try FilePair(persistence)
        observations.append(.init(name: label, outcome: result, before: before, after: after))
        check(result == "unsupportedVersion", "\(label): original unsupported-version error")
        unchanged(before, after, label)
    }

    static func snapshot(revision: UInt64) -> StudyWorkspaceSnapshot {
        let firstProfile = UUID(uuidString: "10000000-0000-0000-0000-000000000001")!
        let secondProfile = UUID(uuidString: "10000000-0000-0000-0000-000000000002")!
        let firstGroup = UUID(uuidString: "20000000-0000-0000-0000-000000000001")!
        let secondGroup = UUID(uuidString: "20000000-0000-0000-0000-000000000002")!
        let firstTab = UUID(uuidString: "30000000-0000-0000-0000-000000000001")!
        let secondTab = UUID(uuidString: "30000000-0000-0000-0000-000000000002")!
        let otzaria = TextLocator(backend: .otzaria, workKey: "42", position: .legacyLine(7))
        let sefaria = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1:3"))
        var value = StudyWorkspaceSnapshot()
        value.revision = revision
        value.migratedLegacySession = true
        value.profiles = [
            .init(id: firstProfile, name: "לימוד יומי \(revision)", symbol: "book", order: 0, color: .blue),
            .init(id: secondProfile, name: "מקורות", symbol: "books.vertical", order: 1)
        ]
        value.groups = [
            .init(id: firstGroup, profileID: firstProfile, name: "עיון", order: 0,
                  tabs: [.init(backend: .otzaria, session: .init(
                    id: firstTab, bookId: 42, bookTitle: "בְּרֵאשִׁית", backendLocator: otzaria,
                    contentId: 7, locator: otzaria, page: 2, part: 1,
                    scrollPosition: CGPoint(x: 0, y: 148), selectedRange: NSRange(location: 3, length: 5),
                    expandedNodeIDs: [42, 7], sidebarScrollPosition: CGPoint(x: 0, y: 70),
                    isSidebarCollapsed: false, searchText: "אור", searchModeRaw: 0, nearDistance: 5,
                    highlightTerms: ["אור"], studyLayout: .init(mode: .parallel, activeSourceLocator: otzaria)))],
                  activeTabID: firstTab),
            .init(id: secondGroup, profileID: secondProfile, name: "מקרא", order: 0,
                  tabs: [.init(backend: .sefaria, session: .init(
                    id: secondTab, bookId: 91, bookTitle: "Genesis", backendLocator: sefaria,
                    locator: sefaria, selectedRange: NSRange(location: 2, length: 4),
                    studyLayout: .init(mode: .integrated, activeSourceLocator: sefaria),
                    selectedTextVersion: .init(title: "מהדורת בדיקה", language: "he")))],
                  activeTabID: secondTab)
        ]
        value.scenes = [
            "scene-one": .init(profileID: firstProfile, groupID: firstGroup,
                               activeTabIDsByGroup: [firstGroup: firstTab]),
            "scene-two": .init(profileID: secondProfile, groupID: secondGroup,
                               activeTabIDsByGroup: [secondGroup: secondTab])
        ]
        value.lastActiveSceneID = "scene-two"
        return value
    }

    static func encoded(_ value: StudyWorkspaceSnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(value)
    }

    mutating func run() throws {
        let initial = Self.snapshot(revision: 1)
        let next = Self.snapshot(revision: 2)
        let currentBytes = try Self.encoded(initial)
        var futureFull = initial
        futureFull.version = StudyWorkspaceSnapshot.currentVersion + 1
        let futureCases: [(String, Data)] = [
            ("future-minimal", Data(#"{"version":2}"#.utf8)),
            ("future-incompatible", Data(#"{"version":2,"profiles":{"next":"schema"},"groups":null,"opaque":"שמור"}"#.utf8)),
            ("future-current-shaped", try Self.encoded(futureFull)),
            ("future-large", Data(#"{"version":9223372036854775807,"newPayload":[1,2,3]}"#.utf8)),
            ("unsupported-old", Data(#"{"version":0,"previousSchema":true}"#.utf8))
        ]
        for (name, bytes) in futureCases {
            let persistence = try fixture(name, primary: bytes, backup: currentBytes)
            try rejects(persistence, "\(name) load") { _ = try persistence.load() }
            try rejects(persistence, "\(name) save") { try persistence.save(next) }
        }

        let future = futureCases[1].1
        let futureWithoutBackup = try fixture("future-no-backup", primary: future, backup: nil)
        try rejects(futureWithoutBackup, "future without backup load") { _ = try futureWithoutBackup.load() }
        try rejects(futureWithoutBackup, "future without backup save") { try futureWithoutBackup.save(next) }

        let futureBackup = try fixture("valid-primary-future-backup", primary: currentBytes, backup: future)
        let priorFutureBackup = try FilePair(futureBackup)
        check(try futureBackup.load() == initial, "valid current primary loads despite unused future backup")
        unchanged(priorFutureBackup, try FilePair(futureBackup), "current primary load")
        try rejects(futureBackup, "save preserves future backup") { try futureBackup.save(next) }

        let corruptWithFutureBackup = try fixture("corrupt-primary-future-backup",
                                                  primary: Data(#"{"version":1,"profiles":null}"#.utf8), backup: future)
        try rejects(corruptWithFutureBackup, "corrupt current/future backup load") { _ = try corruptWithFutureBackup.load() }
        try rejects(corruptWithFutureBackup, "corrupt current/future backup save") { try corruptWithFutureBackup.save(next) }

        let absentWithFutureBackup = try fixture("absent-primary-future-backup", primary: nil, backup: future)
        let absentBefore = try FilePair(absentWithFutureBackup)
        check(try absentWithFutureBackup.load() == nil, "missing primary keeps original no-restore behavior")
        unchanged(absentBefore, try FilePair(absentWithFutureBackup), "missing primary load")
        try rejects(absentWithFutureBackup, "save with absent primary preserves future backup") {
            try absentWithFutureBackup.save(next)
        }

        var invalidMembership = initial
        invalidMembership.profiles = []
        let corruptCases: [(String, Data)] = [
            ("malformed-json", Data(#"{"version":1,"profiles":["#.utf8)),
            ("current-incompatible", Data(#"{"version":1,"profiles":null,"groups":42}"#.utf8)),
            ("current-invalid-membership", try Self.encoded(invalidMembership)),
            ("missing-envelope", Data(#"{"profiles":[],"groups":[]}"#.utf8))
        ]
        for (name, bytes) in corruptCases {
            let persistence = try fixture(name, primary: bytes, backup: currentBytes)
            let before = try FilePair(persistence)
            check(try persistence.load() == initial, "\(name): original backup recovery")
            let afterLoad = try FilePair(persistence)
            observations.append(.init(name: "\(name) load", outcome: "success", before: before, after: afterLoad))
            unchanged(before, afterLoad, "\(name) load")
            try persistence.save(next)
            let afterSave = try FilePair(persistence)
            observations.append(.init(name: "\(name) save", outcome: "success", before: afterLoad, after: afterSave))
            check(try persistence.load() == next, "\(name): current save remains available")
            check(afterSave.backup == before.backup, "\(name): corrupt primary never poisons or rewrites backup")
        }

        let current = try fixture("current-roundtrip", primary: nil, backup: nil)
        try current.save(initial)
        check(try current.load() == initial, "original profiles/tabs/locators/selections roundtrip")
        let beforeSecond = try FilePair(current)
        check(beforeSecond.backup.data == nil, "first save creates no artificial backup")
        try current.save(next)
        let afterSecond = try FilePair(current)
        observations.append(.init(name: "current roundtrip save", outcome: "success", before: beforeSecond, after: afterSecond))
        check(try current.load() == next, "current second save loads exact next snapshot")
        check(afterSecond.backup.data == beforeSecond.primary.data, "current save archives exact prior bytes")
        check(try JSONDecoder().decode(StudyWorkspaceSnapshot.self, from: afterSecond.backup.data!) == initial,
              "current backup remains complete original snapshot")
        check(afterSecond.primary.inode != beforeSecond.primary.inode, "current replacement remains atomic")

        let badBackup = try fixture("malformed-backup", primary: currentBytes, backup: Data("broken backup".utf8))
        try badBackup.save(next)
        check(try badBackup.load() == next, "malformed backup does not block valid current save")
        check(try Data(contentsOf: badBackup.backupURL) == currentBytes, "validated primary repairs corrupt backup")

        let corruptAlone = try fixture("corrupt-without-backup", primary: corruptCases[0].1, backup: nil)
        check(outcome { _ = try corruptAlone.load() }.hasPrefix("error:"), "unrecoverable current corruption still throws")
        try corruptAlone.save(next)
        check(try corruptAlone.load() == next, "current corruption without backup permits explicit valid save")
        check(!FileManager.default.fileExists(atPath: corruptAlone.backupURL.path), "corrupt current is not archived as good backup")

        try rejects(current, "unsupported input snapshot save") { try current.save(futureFull) }
    }
}

@main
private enum Main {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        var controls = Controls(root: root)
        try controls.run()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(controls.observations).write(to: root.appendingPathComponent("observations.json"))
        print("RESULT {\"passed\":\(controls.passed),\"failed\":\(controls.failed)}")
        if controls.failed > 0 { exit(1) }
    }
}
'''


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--swiftc", required=True)
    args = parser.parse_args()
    repo, out = args.repo.resolve(), args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    inputs = out / "inputs"
    before = {path: sha(repo / path) for path in SOURCES}
    for source in SOURCES:
        target = inputs / source
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(repo / source, target)
    driver = out / "WorkspaceSchemaControls.swift"
    driver.write_text(SWIFT, encoding="utf-8")
    executable = out / "workspace-schema-controls"
    cache = out / "module-cache"
    cache.mkdir()
    command = [args.swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library",
               "-module-cache-path", str(cache), *[str(inputs / source) for source in SOURCES],
               str(driver), "-o", str(executable)]
    version = subprocess.run([args.swiftc, "--version"], capture_output=True, text=True, check=True).stdout
    compiled = subprocess.run(command, capture_output=True, text=True)
    (out / "compile.log").write_text(compiled.stdout + compiled.stderr)
    result = {"scope": "six complete original sources; real temporary files; no model doubles; no UIKit/full-app claim",
              "toolchain": version.strip(), "compiler_command": command, "compile_exit": compiled.returncode,
              "source_sha256": before, "harness_sha256": sha(Path(__file__)), "driver_sha256": sha(driver)}
    status = compiled.returncode
    if compiled.returncode == 0:
        executed = subprocess.run([str(executable), str(out / "filesystem")], capture_output=True, text=True)
        (out / "test.log").write_text(executed.stdout + executed.stderr)
        print(executed.stdout, end="")
        print(executed.stderr, end="", file=sys.stderr)
        result["run_exit"] = executed.returncode
        status = executed.returncode
        for line in executed.stdout.splitlines():
            if line.startswith("RESULT "):
                result.update(json.loads(line.removeprefix("RESULT ")))
        raw = out / "filesystem/observations.json"
        if raw.exists():
            observations = json.loads(raw.read_text())
            for observation in observations:
                for phase in ("before", "after"):
                    for which in ("primary", "backup"):
                        stamp = observation[phase][which]
                        data = stamp.pop("data", None)
                        stamp["exists"] = data is not None
                        stamp["sha256"] = hashlib.sha256(base64.b64decode(data)).hexdigest() if data is not None else None
            evidence = out / "FILESYSTEM_EVIDENCE.json"
            evidence.write_text(json.dumps(observations, indent=2) + "\n")
            result["filesystem_evidence_sha256"] = sha(evidence)
    else:
        print(compiled.stdout + compiled.stderr, file=sys.stderr)
    after = {path: sha(repo / path) for path in SOURCES}
    result["source_unchanged_during_run"] = before == after
    if before != after:
        status = 2
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))
    return status


if __name__ == "__main__":
    sys.exit(main())
