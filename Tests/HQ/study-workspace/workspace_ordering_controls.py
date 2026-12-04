#!/usr/bin/env python3
"""Compile eight complete original workspace files and test persisted ordering.

Uses the real Store, Models, Persistence and Observation implementation against
isolated files. No extraction, model/store/persistence doubles or rendered UI
acceptance. Existing native and faithful-workspace suites are not rerun here.
"""
import argparse
import hashlib
import json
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
    "Source/ChavrusaText/StudyWorkspace/StudyWorkspaceMappingOwnership.swift",
    "Source/ChavrusaText/StudyWorkspace/StudyWorkspaceStore.swift",
]
SWIFT = r'''
import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

@MainActor private final class PublicationObserver: StudyWorkspaceSnapshotObserver {
    var willCount = 0
    var didCount = 0
    func workspaceSnapshotWillPublish(before: StudyWorkspaceSnapshot?, after: StudyWorkspaceSnapshot) { willCount += 1 }
    func workspaceSnapshotDidPublish(_ snapshot: StudyWorkspaceSnapshot) { didCount += 1 }
    func workspaceSnapshotOwnerDidRetire() {}
}

@MainActor private struct Fixture {
    let store: StudyWorkspaceStore
    let persistence: StudyWorkspacePersistence
    let initialProfile: UUID
    let initialGroup: UUID
    let originalDocument: ReaderDocumentTab
}

@MainActor private final class Checks {
    let root: URL
    var passed = 0
    var failed = 0
    var observations: [[String: Any]] = []
    init(root: URL) { self.root = root }

    func check(_ condition: Bool, _ message: String) {
        if condition { passed += 1; print("PASS \(message)") }
        else { failed += 1; print("FAIL \(message)") }
    }

    func fixture(_ name: String) throws -> Fixture {
        let directory = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let canonical = directory.appendingPathComponent("legacy.json")
        try Data("isolated original legacy bytes".utf8).write(to: canonical)
        let persistence = StudyWorkspacePersistence(url: directory.appendingPathComponent("workspace.json"))
        let store = StudyWorkspaceStore(persistence: persistence, canonicalSessionURL: canonical)
        let id = UUID()
        let locator = TextLocator(backend: .otzaria, workKey: "book:17", position: .legacyLine(120))
        let document = ReaderDocumentTab(backend: .otzaria, session: .init(
            id: id, bookId: 17, bookTitle: "שבת", backendLocator: locator,
            contentId: 120, locator: locator, page: 3,
            scrollPosition: CGPoint(x: 0, y: 812), selectedRange: NSRange(location: 9, length: 4)))
        try store.attach(scene: "window-a", legacyTabs: [document], activeID: id)
        return .init(store: store, persistence: persistence,
                     initialProfile: store.snapshot!.profiles[0].id,
                     initialGroup: store.snapshot!.groups[0].id, originalDocument: document)
    }

    func profiles(_ snapshot: StudyWorkspaceSnapshot) -> [StudyProfile] {
        snapshot.profiles.sorted { $0.order < $1.order }
    }
    func groups(_ snapshot: StudyWorkspaceSnapshot, _ profile: UUID) -> [StudyTabGroup] {
        snapshot.groups.filter { $0.profileID == profile }.sorted { $0.order < $1.order }
    }
    func record(_ name: String, before: [Int], after: [Int], sortedNames: [String]) {
        observations.append(["case": name, "priorOrders": before,
                             "afterOrders": after, "displayOrderNames": sortedNames])
    }
    func cold(_ fixture: Fixture) -> StudyWorkspaceSnapshot? {
        StudyWorkspaceStore(persistence: fixture.persistence).snapshot
    }
    func identity(_ url: URL) throws -> UInt64 {
        (try FileManager.default.attributesOfItem(atPath: url.path)[.systemFileNumber] as! NSNumber).uint64Value
    }

    func profileAppend() throws {
        let f = try fixture("profile-deletions")
        let b = try f.store.addProfile(name: "B", symbol: "book", color: .blue)
        let c = try f.store.addProfile(name: "C", symbol: "book", color: .green)
        let d = try f.store.addProfile(name: "D", symbol: "book", color: .purple)
        check(profiles(f.store.snapshot!).map(\.order) == [0, 1, 2, 3], "ordinary profile creation preserves original order")
        try f.store.deleteProfile(b); try f.store.deleteProfile(c)
        let before = f.store.snapshot!
        check(profiles(before).map(\.id) == [f.initialProfile, d] && profiles(before).map(\.order) == [0, 3],
              "two interior profile deletions create genuine original gap")
        let observer = PublicationObserver()
        _ = f.store.observeSnapshotPublication(observer)
        let e = try f.store.addProfile(name: "E", symbol: "star", color: .red)
        let after = f.store.snapshot!
        record("profile append", before: profiles(before).map(\.order),
               after: profiles(after).map(\.order), sortedNames: profiles(after).map(\.name))
        check(profiles(after).map(\.id) == [f.initialProfile, d, e], "new profile follows every retained profile after deletions")
        check(after.profiles.first { $0.id == e }!.order > before.profiles.map(\.order).max()!,
              "new profile has a strictly later order")
        check(after.profiles.filter { $0.id != e } == before.profiles, "profile append preserves existing names colors IDs and order values")
        check(after.groups.filter { $0.profileID != e } == before.groups && after.scenes == before.scenes,
              "profile append preserves existing groups documents and scene selections")
        check(after.profiles.first { $0.id == e }?.color == .red &&
              after.groups.filter { $0.profileID == e }.count == 1 &&
              after.groups.first { $0.profileID == e }?.tabs.isEmpty == true,
              "new profile retains original color and genuine empty-group behavior")
        check(after.revision == before.revision + 1 && observer.willCount == 1 && observer.didCount == 1,
              "profile append uses one original persisted publication")
        check(cold(f) == after, "profile append snapshot round-trips through original persistence")
        check(profiles(cold(f)!).map(\.id) == [f.initialProfile, d, e], "profile append display order survives cold Store load")
    }

    func groupAppend() throws {
        let f = try fixture("group-deletions")
        let b = try f.store.addGroup(profileID: f.initialProfile, name: "B")
        let c = try f.store.addGroup(profileID: f.initialProfile, name: "C")
        let d = try f.store.addGroup(profileID: f.initialProfile, name: "D")
        check(groups(f.store.snapshot!, f.initialProfile).map(\.order) == [0, 1, 2, 3],
              "ordinary group creation preserves original order")
        try f.store.deleteGroup(b); try f.store.deleteGroup(c)
        let before = f.store.snapshot!
        check(groups(before, f.initialProfile).map(\.id) == [f.initialGroup, d] &&
              groups(before, f.initialProfile).map(\.order) == [0, 3],
              "two interior group deletions create genuine original gap")
        let copied = f.originalDocument.reidentified()
        let e = try f.store.addGroup(profileID: f.initialProfile, name: "E", tabs: [copied], activeID: copied.id)
        let after = f.store.snapshot!
        record("group append", before: groups(before, f.initialProfile).map(\.order),
               after: groups(after, f.initialProfile).map(\.order),
               sortedNames: groups(after, f.initialProfile).map(\.name))
        check(groups(after, f.initialProfile).map(\.id) == [f.initialGroup, d, e],
              "new group follows every retained group after deletions")
        check(after.groups.first { $0.id == e }!.order > groups(before, f.initialProfile).map(\.order).max()!,
              "new group has a strictly later order")
        check(after.groups.filter { $0.id != e } == before.groups &&
              after.profiles == before.profiles && after.scenes == before.scenes,
              "group append preserves existing group order documents profiles and scenes")
        check(after.groups.first { $0.id == e }?.tabs == [copied] &&
              after.groups.first { $0.id == e }?.activeTabID == copied.id,
              "new group preserves supplied document UUID locator selection and active ID")
        check(after.revision == before.revision + 1, "group append retains original one-transaction revision")
        check(cold(f) == after, "group append snapshot round-trips through original persistence")
        check(groups(cold(f)!, f.initialProfile).map(\.id) == [f.initialGroup, d, e],
              "group append display order survives cold Store load")
        try f.store.orderGroups([e, d, f.initialGroup], profileID: f.initialProfile)
        let next = try f.store.addGroup(profileID: f.initialProfile, name: "after explicit reorder")
        check(groups(f.store.snapshot!, f.initialProfile).map(\.id) == [e, d, f.initialGroup, next],
              "explicit original reorder still controls subsequent append")
    }

    func groupMove() throws {
        let f = try fixture("group-move")
        let b = try f.store.addGroup(profileID: f.initialProfile, name: "B")
        let c = try f.store.addGroup(profileID: f.initialProfile, name: "C")
        let d = try f.store.addGroup(profileID: f.initialProfile, name: "D")
        try f.store.deleteGroup(b); try f.store.deleteGroup(c)
        let sourceProfile = try f.store.addProfile(name: "source", symbol: "book")
        let movedID = f.store.snapshot!.groups.first { $0.profileID == sourceProfile }!.id
        let document = f.originalDocument.reidentified()
        try f.store.saveTabs([document], activeID: document.id, groupID: movedID)
        try f.store.transaction { value in
            value.groups[value.groups.firstIndex { $0.id == movedID }!].order = Int.max
            value.scenes["window-b"] = .init(profileID: sourceProfile, groupID: movedID)
        }
        let before = f.store.snapshot!
        let original = before.groups.first { $0.id == movedID }!
        try f.store.moveGroup(movedID, to: f.initialProfile)
        let after = f.store.snapshot!
        let moved = after.groups.first { $0.id == movedID }!
        record("group destination move", before: groups(before, f.initialProfile).map(\.order),
               after: groups(after, f.initialProfile).map(\.order),
               sortedNames: groups(after, f.initialProfile).map(\.name))
        check(groups(after, f.initialProfile).map(\.id) == [f.initialGroup, d, movedID],
              "moved group follows every retained destination group after deletions")
        check(moved.order > groups(before, f.initialProfile).map(\.order).max()!,
              "destination order ignores moved group's exhausted source order")
        check(after.groups.filter { $0.profileID == f.initialProfile && $0.id != movedID } ==
              before.groups.filter { $0.profileID == f.initialProfile },
              "move preserves original destination values without renumbering")
        check(moved.id == original.id && moved.tabs == original.tabs &&
              moved.activeTabID == original.activeTabID && moved.name == original.name,
              "move retains original document identities locators ranges and active tab")
        check(after.scenes["window-b"]?.groupID == movedID &&
              after.scenes["window-b"]?.profileID == f.initialProfile &&
              after.scenes["window-a"] == before.scenes["window-a"],
              "move updates only the selected group's original scene membership")
        check(groups(after, sourceProfile).count == 1 && groups(after, sourceProfile)[0].tabs.isEmpty &&
              groups(after, sourceProfile)[0].order == 0,
              "moving last source group preserves its original empty replacement")
        check(after.revision == before.revision + 1, "move uses original transaction revision")
        check(cold(f) == after, "moved group snapshot survives original cold Store load")
        check(groups(cold(f)!, f.initialProfile).map(\.id) == [f.initialGroup, d, movedID],
              "moved destination order survives cold Store load")
        let observer = PublicationObserver()
        _ = f.store.observeSnapshotPublication(observer)
        try f.store.moveGroup(movedID, to: f.initialProfile)
        let noOp = f.store.snapshot!
        check(noOp.groups == after.groups && noOp.scenes == after.scenes && noOp.profiles == after.profiles,
              "same-profile move preserves original no-op records")
        check(noOp.revision == after.revision + 1 && observer.didCount == 1,
              "same-profile move retains existing transaction publication semantics")
    }

    func exhaustedOrder(_ operation: String) throws {
        let f = try fixture("exhausted-" + operation)
        var movedID: UUID?
        if operation == "move" {
            let source = try f.store.addProfile(name: "source", symbol: "book")
            movedID = f.store.snapshot!.groups.first { $0.profileID == source }!.id
        }
        try f.store.transaction { value in
            if operation == "profile" { value.profiles[0].order = Int.max }
            else { value.groups[value.groups.firstIndex { $0.id == f.initialGroup }!].order = Int.max }
        }
        let before = f.store.snapshot!
        let file = f.persistence.url
        let backup = f.persistence.backupURL
        let priorBytes = try Data(contentsOf: file)
        let backupBytes = try Data(contentsOf: backup)
        let priorInode = try identity(file); let backupInode = try identity(backup)
        let observer = PublicationObserver()
        _ = f.store.observeSnapshotPublication(observer)
        // The original Store intentionally retains this source weakly.
        let mappingSource = f.store.mappingSource(scene: "window-a")
        let epoch = mappingSource.event.epoch
        var rejected = false
        do {
            switch operation {
            case "profile": _ = try f.store.addProfile(name: "refused", symbol: "book")
            case "group": _ = try f.store.addGroup(profileID: f.initialProfile, name: "refused")
            default: try f.store.moveGroup(movedID!, to: f.initialProfile)
            }
        } catch StudyWorkspaceError.invalidMembership { rejected = true }
        check(rejected, "\(operation) exhausted order returns existing membership error")
        check(f.store.snapshot == before, "\(operation) exhausted order leaves visible snapshot and revision intact")
        check(try Data(contentsOf: file) == priorBytes && identity(file) == priorInode,
              "\(operation) exhausted order preserves primary bytes and inode")
        check(try Data(contentsOf: backup) == backupBytes && identity(backup) == backupInode,
              "\(operation) exhausted order preserves backup bytes and inode")
        check(observer.willCount == 0 && observer.didCount == 0 &&
              mappingSource.event.epoch == epoch,
              "\(operation) exhausted order publishes no snapshot or mapping change")
        check(cold(f) == before, "\(operation) exhausted order preserves cold reload")
    }

    func boundaryAndScopeControls() throws {
        for operation in ["profile", "group"] {
            let f = try fixture("last-order-" + operation)
            try f.store.transaction { value in
                if operation == "profile" { value.profiles[0].order = Int.max - 1 }
                else { value.groups[0].order = Int.max - 1 }
            }
            let before = f.store.snapshot!
            let id = operation == "profile"
                ? try f.store.addProfile(name: "last valid", symbol: "book")
                : try f.store.addGroup(profileID: f.initialProfile, name: "last valid")
            let after = f.store.snapshot!
            let actual = operation == "profile"
                ? after.profiles.first { $0.id == id }!.order
                : after.groups.first { $0.id == id }!.order
            check(actual == Int.max, "\(operation) permits the final representable later order without overflow")
            check(operation == "profile"
                  ? after.profiles.filter { $0.id != id } == before.profiles
                  : after.groups.filter { $0.id != id } == before.groups,
                  "\(operation) boundary append does not renumber existing records")
        }
        let f = try fixture("profile-local-order")
        let foreign = try f.store.addProfile(name: "foreign", symbol: "book")
        try f.store.transaction { value in
            value.groups[value.groups.firstIndex { $0.profileID == foreign }!].order = Int.max
        }
        let before = f.store.snapshot!
        let added = try f.store.addGroup(profileID: f.initialProfile, name: "local")
        check(f.store.snapshot!.groups.first { $0.id == added }!.order == 1,
              "unrelated profile's exhausted group order does not block local append")
        check(f.store.snapshot!.groups.filter { $0.profileID == foreign } == before.groups.filter { $0.profileID == foreign },
              "local append preserves unrelated profile groups")
    }

    func run() throws {
        try profileAppend(); try groupAppend(); try groupMove()
        for operation in ["profile", "group", "move"] { try exhaustedOrder(operation) }
        try boundaryAndScopeControls()
    }
}

@main private enum Main {
    @MainActor static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let checks = Checks(root: root)
        try checks.run()
        try JSONSerialization.data(withJSONObject: checks.observations, options: [.prettyPrinted, .sortedKeys])
            .write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
        print("RESULT {\"passed\":\(checks.passed),\"failed\":\(checks.failed)}")
        if checks.failed > 0 { exit(1) }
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
    repo = args.repo.resolve()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    before = {p: sha(repo / p) for p in SOURCES}
    copies = []
    for p in SOURCES:
        dest = out / "source" / p
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(repo / p, dest)
        copies.append(dest)
    driver = out / "WorkspaceOrderingControls.swift"
    driver.write_text(SWIFT, encoding="utf-8")
    cache = out / "module-cache"
    cache.mkdir()
    executable = out / "workspace-ordering-controls"
    command = [args.swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library",
               "-module-cache-path", str(cache), *map(str, copies), str(driver), "-o", str(executable)]
    version = subprocess.run([args.swiftc, "--version"], capture_output=True, text=True, check=True).stdout.strip()
    compiled = subprocess.run(command, capture_output=True, text=True)
    (out / "compile.log").write_text(compiled.stdout + compiled.stderr)
    result = {"scope": "eight complete original files; real Store/Observation/persistence and isolated files; no rendered UI claim",
              "toolchain": version, "compiler_command": command, "compile_exit": compiled.returncode,
              "source_sha256": before, "harness_sha256": sha(Path(__file__)), "driver_sha256": sha(driver)}
    status = compiled.returncode
    if status == 0:
        ran = subprocess.run([str(executable), str(out / "fixtures"), str(out / "ORDER_EVIDENCE.json")],
                             capture_output=True, text=True)
        (out / "test.log").write_text(ran.stdout + ran.stderr)
        print(ran.stdout, end="")
        print(ran.stderr, end="", file=sys.stderr)
        result["run_exit"] = status = ran.returncode
        for line in ran.stdout.splitlines():
            if line.startswith("RESULT "):
                result.update(json.loads(line.removeprefix("RESULT ")))
        if (out / "ORDER_EVIDENCE.json").exists():
            result["order_evidence_sha256"] = sha(out / "ORDER_EVIDENCE.json")
    else:
        print(compiled.stdout + compiled.stderr, file=sys.stderr)
    result["sources_unchanged_during_run"] = before == {p: sha(repo / p) for p in SOURCES}
    if not result["sources_unchanged_during_run"]:
        status = 2
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))
    return status


if __name__ == "__main__":
    sys.exit(main())
