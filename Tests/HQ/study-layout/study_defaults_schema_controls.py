#!/usr/bin/env python3
"""Exercise original defaults and verbatim Save Defaults callbacks in real suites.

The three complete Foundation production files are compiled unchanged. Only the
three Button action bodies are extracted from the original controls file. The
probe supplies their captured reader preference/locator and an isolated real
LibraryStudyLayoutDefaults instance; it does not render SwiftUI or claim UI
acceptance. No write reaches the application's standard preference domain.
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
]
CONTROLS = "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutControls.swift"
BUTTONS = {
    "book": 'Button(text("For This Book", "לספר הזה")) {',
    "category": 'Button(text("Layout and Size for This Category", "פריסה וגודל לקטגוריה הזאת")) {',
    "global": 'Button(text("Layout and Size for All Books", "פריסה וגודל לכל הספרים")) {',
}

SWIFT = r'''
import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

// This alias is the full original production class, not a substitute store.
private typealias OriginalDefaultsStore = LibraryStudyLayoutDefaults
private struct OriginalStoreAccess { let shared: OriginalDefaultsStore }
private struct CapturedReader { var studyLayoutPreferences: LibraryStudyLayoutPreferences }

@MainActor
private final class OriginalSaveActions {
    // A lexical receiver supplies an isolated instance to the verbatim bodies.
    // It prevents the original `.shared` expression from reaching .standard.
    private let LibraryStudyLayoutDefaults: OriginalStoreAccess
    private let viewModel: CapturedReader
    private let work: TextLocator
    private let category = 7
    private let hebrew: Bool
    var savedMessage: String?

    init(store: OriginalDefaultsStore, preferences: LibraryStudyLayoutPreferences,
         work: TextLocator, hebrew: Bool) {
        LibraryStudyLayoutDefaults = OriginalStoreAccess(shared: store)
        viewModel = CapturedReader(studyLayoutPreferences: preferences)
        self.work = work
        self.hebrew = hebrew
    }

    private func text(_ english: String, _ hebrewText: String) -> String {
        hebrew ? hebrewText : english
    }

    func bookAction() { /*__BOOK_ACTION__*/ }
    func categoryAction() { /*__CATEGORY_ACTION__*/ }
    func globalAction() { /*__GLOBAL_ACTION__*/ }

    func perform(_ action: String) {
        switch action {
        case "book": bookAction()
        case "category": categoryAction()
        case "global": globalAction()
        default: preconditionFailure("Unknown control")
        }
    }
}

private struct Observation: Codable {
    let name: String
    let before: Data?
    let after: Data?
    let message: String?
}

@MainActor
private struct Suite {
    var passed = 0
    var failed = 0
    var observations: [Observation] = []
    let key = "study-defaults-controls"
    let work = TextLocator(backend: .otzaria, workKey: "book:7", position: .legacyLine(12))
    let otherWork = TextLocator(backend: .otzaria, workKey: "book:8", position: .legacyLine(1))
    let actions = ["book", "category", "global"]

    mutating func check(_ condition: Bool, _ label: String) {
        if condition { passed += 1; print("PASS \(label)") }
        else { failed += 1; print("FAIL \(label)") }
    }

    func fixture() -> (name: String, defaults: UserDefaults, store: OriginalDefaultsStore) {
        let name = "OTZCompletionStudyDefaults.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.set("untouched", forKey: "unrelated")
        return (name, defaults, OriginalDefaultsStore(defaults: defaults, storageKey: key))
    }

    func requested() -> LibraryStudyLayoutPreferences {
        .init(mode: .page, selectedGroupIDs: ["otzaria|rashi"], commentaryFontSize: 29,
              columns: 2, activeSourceLocator: work, collapsedSourceIDs: ["local"], entrySourceCharacterIndex: 8)
    }

    func cachedState(_ store: OriginalDefaultsStore) -> [LibraryStudyLayoutPreferences] {
        [store.resolve(work: work, categoryID: 7),
         store.resolve(work: otherWork, categoryID: 7),
         store.resolve(work: nil, categoryID: nil)]
    }

    func seed(_ store: OriginalDefaultsStore) {
        store.saveGlobal(.init(mode: .integrated, commentaryFontSize: 18))
        store.saveCategory(.init(mode: .book, commentaryFontSize: 22), backend: .otzaria, categoryID: 7)
        store.saveWork(.init(mode: .parallel, selectedGroupIDs: ["existing"], commentaryFontSize: 24), work: work)
    }

    func failureMessage(_ hebrew: Bool) -> String {
        hebrew ? "לא ניתן לשמור את ברירות המחדל. ההעדפות הקיימות נשמרו."
               : "Layout defaults could not be saved. Existing preferences were preserved."
    }

    func successMessage(_ action: String, _ hebrew: Bool) -> String {
        switch action {
        case "book": hebrew ? "ברירות המחדל נשמרו לספר הזה." : "Defaults saved for this book."
        case "category": hebrew ? "ברירות המחדל של הפריסה נשמרו לקטגוריה הזאת." : "Layout defaults saved for this category."
        default: hebrew ? "ברירות המחדל הכלליות של הפריסה נשמרו." : "General layout defaults saved."
        }
    }

    func resolved(_ action: String, _ store: OriginalDefaultsStore) -> LibraryStudyLayoutPreferences {
        store.resolve(work: action == "global" ? nil : work, categoryID: action == "category" ? 7 : nil)
    }

    mutating func run() throws {
        let original = fixture()
        seed(original.store)
        var shape = try JSONSerialization.jsonObject(with: original.defaults.data(forKey: key)!) as! [String: Any]
        shape["version"] = 2
        let futureShaped = try JSONSerialization.data(withJSONObject: shape, options: [.sortedKeys])
        original.defaults.removePersistentDomain(forName: original.name)
        let futures: [(String, Data)] = [
            ("minimal", Data(#"{"version":2}"#.utf8)),
            ("incompatible", Data(#"{"version":2,"global":["future"],"opaque":"שמור"}"#.utf8)),
            ("current-shaped", futureShaped),
            ("older-unsupported", Data(#"{"version":0,"previous":"schema"}"#.utf8))
        ]
        for (kind, future) in futures {
            for action in actions {
                for hebrew in [false, true] {
                    let f = fixture()
                    defer { f.defaults.removePersistentDomain(forName: f.name) }
                    f.defaults.set(future, forKey: key)
                    let beforeCache = cachedState(f.store)
                    let body = OriginalSaveActions(store: f.store, preferences: requested(), work: work, hebrew: hebrew)
                    body.perform(action)
                    let after = f.defaults.data(forKey: key)
                    let name = "\(kind)/\(action)/\(hebrew ? "he" : "en")"
                    observations.append(.init(name: name, before: future, after: after, message: body.savedMessage))
                    check(after == future, "\(name): future bytes preserved")
                    check(cachedState(f.store) == beforeCache, "\(name): rejected save does not change fallback cache")
                    check(body.savedMessage == failureMessage(hebrew), "\(name): original callback reports failure truthfully")
                    check(f.defaults.string(forKey: "unrelated") == "untouched", "\(name): unrelated preference preserved")
                }
            }
        }

        for action in actions {
            let f = fixture()
            defer { f.defaults.removePersistentDomain(forName: f.name) }
            seed(f.store)
            let beforeCache = cachedState(f.store)
            f.defaults.set(futureShaped, forKey: key)
            let body = OriginalSaveActions(store: f.store, preferences: requested(), work: work, hebrew: true)
            body.perform(action)
            observations.append(.init(name: "late-future/\(action)", before: futureShaped,
                                      after: f.defaults.data(forKey: key), message: body.savedMessage))
            check(f.defaults.data(forKey: key) == futureShaped, "late-future/\(action): cache never authorizes overwriting new durable version")
            check(cachedState(f.store) == beforeCache, "late-future/\(action): prior accepted cache remains unchanged")
            check(body.savedMessage == failureMessage(true), "late-future/\(action): original callback reports refusal")
        }

        for warm in [false, true] {
            let f = fixture()
            defer { f.defaults.removePersistentDomain(forName: f.name) }
            if warm { seed(f.store) }
            f.defaults.set(futureShaped, forKey: key)
            let beforeCache = cachedState(f.store)
            f.store.removeWork(work)
            observations.append(.init(name: "remove/\(warm)", before: futureShaped,
                                      after: f.defaults.data(forKey: key), message: nil))
            check(f.defaults.data(forKey: key) == futureShaped, "remove/\(warm): future bytes preserved")
            check(cachedState(f.store) == beforeCache, "remove/\(warm): rejected removal does not mutate cache")
        }

        let currentInputs: [(String, Data?)] = [
            ("empty", nil),
            ("malformed", Data("not-json".utf8)),
            ("current-corrupt", Data(#"{"version":1,"works":null}"#.utf8))
        ]
        for (kind, bytes) in currentInputs {
            for action in actions {
                for hebrew in [false, true] {
                    let f = fixture()
                    defer { f.defaults.removePersistentDomain(forName: f.name) }
                    if let bytes { f.defaults.set(bytes, forKey: key) }
                    let body = OriginalSaveActions(store: f.store, preferences: requested(), work: work, hebrew: hebrew)
                    body.perform(action)
                    let after = f.defaults.data(forKey: key)
                    let fresh = OriginalDefaultsStore(defaults: f.defaults, storageKey: key)
                    let name = "\(kind)/\(action)/\(hebrew ? "he" : "en")"
                    observations.append(.init(name: name, before: bytes, after: after, message: body.savedMessage))
                    check(after != nil && after != bytes, "\(name): ordinary optional-default save remains available")
                    check(resolved(action, fresh) == requested().preset(includingGroups: action == "book"),
                          "\(name): original normalized preset survives fresh store")
                    check(body.savedMessage == successMessage(action, hebrew), "\(name): existing localized success feedback retained")
                }
            }
        }

        let current = fixture()
        defer { current.defaults.removePersistentDomain(forName: current.name) }
        seed(current.store)
        check(current.store.resolve(work: nil, categoryID: nil).mode == .integrated, "current global precedence retained")
        check(current.store.resolve(work: otherWork, categoryID: 7).commentaryFontSize == 22, "current category precedence retained")
        check(current.store.resolve(work: work, categoryID: 7).mode == .parallel, "current work precedence retained")
        check(current.store.resolve(tab: .init(mode: .page), work: work, categoryID: 7).mode == .page, "current tab override retained")
        current.store.removeWork(work)
        check(current.store.resolve(work: work, categoryID: 7).commentaryFontSize == 22, "current removal reveals original category preference")
        let fresh = OriginalDefaultsStore(defaults: current.defaults, storageKey: key)
        check(cachedState(current.store) == cachedState(fresh), "current writes/removal survive fresh store instance")
    }
}

@main
private enum Main {
    @MainActor static func main() throws {
        var suite = Suite()
        try suite.run()
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(suite.observations).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("RESULT {\"passed\":\(suite.passed),\"failed\":\(suite.failed)}")
        if suite.failed > 0 { exit(1) }
    }
}
'''


def digest(data):
    return hashlib.sha256(data).hexdigest()


def extract_body(source, marker):
    if source.count(marker) != 1:
        raise ValueError("Expected one original button action: " + marker)
    start = source.index(marker) + len(marker)
    depth = 1
    for index in range(start, len(source)):
        if source[index] == "{":
            depth += 1
        elif source[index] == "}":
            depth -= 1
            if depth == 0:
                return source[start:index]
    raise ValueError("Unterminated original button action")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--swiftc", required=True)
    args = parser.parse_args()
    repo, out = args.repo.resolve(), args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    all_sources = SOURCES + [CONTROLS]
    hashes = {path: digest((repo / path).read_bytes()) for path in all_sources}
    for path in all_sources:
        target = out / "inputs" / path
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(repo / path, target)
    controls = (repo / CONTROLS).read_text(encoding="utf-8")
    callbacks = {name: extract_body(controls, marker) for name, marker in BUTTONS.items()}
    driver_text = SWIFT
    for name, body in callbacks.items():
        driver_text = driver_text.replace("/*__" + name.upper() + "_ACTION__*/", body)
    driver = out / "OriginalDefaultsControls.swift"
    driver.write_text(driver_text, encoding="utf-8")
    cache = out / "module-cache"; cache.mkdir()
    executable = out / "study-defaults-controls"
    command = [args.swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library",
               "-module-cache-path", str(cache), *[str(out / "inputs" / path) for path in SOURCES],
               str(driver), "-o", str(executable)]
    toolchain = subprocess.run([args.swiftc, "--version"], capture_output=True, text=True, check=True).stdout.strip()
    compiled = subprocess.run(command, capture_output=True, text=True)
    (out / "compile.log").write_text(compiled.stdout + compiled.stderr)
    result = {"scope": "three complete production files, three verbatim original Save callback bodies, real isolated UserDefaults; no SwiftUI/full-app claim",
              "toolchain": toolchain, "compiler_command": command, "compile_exit": compiled.returncode,
              "source_sha256": hashes, "harness_sha256": digest(Path(__file__).read_bytes()),
              "callback_sha256": {name: digest(body.encode()) for name, body in callbacks.items()},
              "driver_sha256": digest(driver.read_bytes())}
    status = compiled.returncode
    if compiled.returncode == 0:
        executed = subprocess.run([str(executable), str(out / "observations.json")], capture_output=True, text=True)
        (out / "test.log").write_text(executed.stdout + executed.stderr)
        print(executed.stdout, end=""); print(executed.stderr, end="", file=sys.stderr)
        result["run_exit"] = status = executed.returncode
        for line in executed.stdout.splitlines():
            if line.startswith("RESULT "):
                result.update(json.loads(line.removeprefix("RESULT ")))
        if (out / "observations.json").exists():
            import base64
            observations = json.loads((out / "observations.json").read_text())
            for row in observations:
                for phase in ("before", "after"):
                    data = row.pop(phase, None)
                    row[phase + "_sha256"] = digest(base64.b64decode(data)) if data is not None else None
            evidence = out / "DEFAULTS_EVIDENCE.json"
            evidence.write_text(json.dumps(observations, ensure_ascii=False, indent=2) + "\n")
            result["defaults_evidence_sha256"] = digest(evidence.read_bytes())
    else:
        print(compiled.stdout + compiled.stderr, file=sys.stderr)
    result["source_unchanged_during_run"] = hashes == {path: digest((repo / path).read_bytes()) for path in all_sources}
    if not result["source_unchanged_during_run"]:
        status = 2
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))
    return status


if __name__ == "__main__":
    sys.exit(main())
