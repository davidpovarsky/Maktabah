#!/usr/bin/env python3
"""Run the original font manager with real CoreText and isolated files on macOS.

The sole production-source adaptation is the Documents-directory lookup: the
compiled copy obtains its root from argument 1. Reversing that one line must
recover the original source byte-for-byte. The complete original AppLogger is
also compiled. No parser, filesystem, registration, or manager double is used.
Each case runs in a fresh process, with process-scoped registrations and copies
of the repository's unmodified SIL Open Font License 1.1 fonts. This proves file
and registration behavior; it does not prove rendered glyph/cache behavior.
"""

import argparse
import hashlib
import json
import pathlib
import platform
import subprocess
import time


MANAGER = "Source/UI/iOS/Managers/UserFontManager.swift"
LOGGER = "Source/Core/Configuration/AppLogger.swift"
FONTS = [
    "Source/Core/Configuration/Typhography/Fonts/Lateef-Regular.ttf",
    "Source/Core/Configuration/Typhography/Fonts/ScheherazadeNew-Regular.ttf",
]
ORIGINAL_LOOKUP = "let urls = fileManager.urls(for: .documentDirectory, in: .userDomainMask)"
ISOLATED_LOOKUP = "let urls = [URL(fileURLWithPath: CommandLine.arguments[1])]"

DRIVER = r'''import Foundation
import AppKit
import CoreText
import CryptoKit
import Darwin

struct Check: Codable {
    let name: String
    let passed: Bool
    let detail: String
}

struct CaseEvidence: Codable {
    let mode: String
    let checks: [Check]
    let observations: [String: String]
    let setupError: String?
}

enum FixtureError: Error { case setup(String) }

@main @MainActor
struct FontImportControls {
    static let fm = FileManager.default
    static var checks: [Check] = []
    static var observations: [String: String] = [:]
    static var root: URL { URL(fileURLWithPath: CommandLine.arguments[1]) }
    static var mode: String { CommandLine.arguments[2] }
    static var sourceA: URL { URL(fileURLWithPath: CommandLine.arguments[3]) }
    static var sourceB: URL { URL(fileURLWithPath: CommandLine.arguments[4]) }
    static var fonts: URL { root.appendingPathComponent("CustomFonts", isDirectory: true) }
    static var old: URL { fonts.appendingPathComponent("User.ttf") }
    static var nameA: String { "Lateef-Regular" }
    static var nameB: String { "ScheherazadeNew-Regular" }

    static func check(_ name: String, _ condition: Bool, _ detail: String = "") {
        checks.append(Check(name: name, passed: condition, detail: detail))
    }

    static func require(_ condition: Bool, _ message: String) throws {
        if !condition { throw FixtureError.setup(message) }
    }

    static func bytes(_ url: URL) -> Data? { try? Data(contentsOf: url) }
    static func inode(_ url: URL) -> UInt64? {
        (try? fm.attributesOfItem(atPath: url.path)[.systemFileNumber] as? NSNumber)?.uint64Value
    }
    static func digest(_ url: URL) -> String {
        guard let data = bytes(url) else { return "MISSING_OR_UNREADABLE" }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    static func available() -> Set<String> {
        Set(CTFontManagerCopyAvailablePostScriptNames() as? [String] ?? [])
    }
    static func register(_ url: URL) -> (Bool, NSError?) {
        var error: Unmanaged<CFError>?
        let accepted = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
        let nativeError = error?.takeRetainedValue()
        return (accepted, nativeError.map { $0 as Error as NSError })
    }
    static func record(_ key: String, _ result: (Bool, NSError?)) {
        observations[key] = "accepted=\(result.0) domain=\(result.1?.domain ?? "none") code=\(result.1?.code ?? 0)"
    }
    static func input(_ file: URL, named: String = "User.ttf", subdir: String = "Input") throws -> URL {
        let directory = root.appendingPathComponent(subdir, isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let result = directory.appendingPathComponent(named)
        try fm.copyItem(at: file, to: result)
        return result
    }
    static func drain() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
    static func seed() async throws -> (Data, UInt64) {
        try fm.createDirectory(at: fonts, withIntermediateDirectories: true)
        try fm.copyItem(at: sourceA, to: old)
        UserFontManager.shared.registerUserFonts()
        await drain()
        try require(UserFontManager.shared.userFontNames == [nameA], "Original lower-case seed registration failed")
        try require(available().contains(nameA), "Seed CoreText availability failed")
        guard let data = bytes(old), let number = inode(old) else {
            throw FixtureError.setup("Missing seed bytes/inode")
        }
        observations["old.sha256.before"] = digest(old)
        observations["old.inode.before"] = String(number)
        return (data, number)
    }
    static func importError(_ url: URL) -> Error? {
        do {
            let value = try UserFontManager.shared.importFont(from: url)
            observations["returnedName"] = value
            return nil
        } catch {
            let ns = error as NSError
            observations["importError"] = "\(ns.domain):\(ns.code):\(ns.localizedDescription)"
            return error
        }
    }
    static func preserved(_ seed: (Data, UInt64), requireInode: Bool = true) {
        check("old durable bytes retained", bytes(old) == seed.0, digest(old))
        if requireInode { check("old inode retained", inode(old) == seed.1, String(describing: inode(old))) }
        check("old original manager entry retained", UserFontManager.shared.userFontNames == [nameA], "\(UserFontManager.shared.userFontNames)")
        check("old native registration available", available().contains(nameA))
    }

    static func run() async throws {
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        try require(getuid() != 0, "Run as ordinary user, not root; permission fixtures require this")
        let manager = UserFontManager.shared
        switch mode {
        case "native-errors":
            let one = try input(sourceA, named: "first.ttf", subdir: "One")
            let two = try input(sourceA, named: "second.ttf", subdir: "Two")
            let first = register(one)
            let same = register(one)
            let duplicate = register(two)
            record("firstRegistration", first)
            record("sameURLRegistration", same)
            record("differentURLSameName", duplicate)
            check("native first registration accepted", first.0)
            check("native same URL is alreadyRegistered", !same.0 && same.1?.domain == kCTFontManagerErrorDomain as String && same.1?.code == CTFontManagerError.alreadyRegistered.rawValue)
            check("native same font can be registered at a different URL on this host", duplicate.0 && duplicate.1 == nil)
        case "first-import", "uppercase-import":
            let filename = mode == "uppercase-import" ? "User.TTF" : "User.ttf"
            let selected = try input(sourceA, named: filename)
            let error = importError(selected)
            await drain()
            let destination = fonts.appendingPathComponent(filename)
            check("first import returns original PostScript name", error == nil && observations["returnedName"] == nameA)
            check("first import durable bytes exact", bytes(destination) == bytes(sourceA))
            check("first import source retained", bytes(selected) == bytes(sourceA))
            check("first import manager entry", manager.userFontNames == [nameA])
            check("first import native registration", available().contains(nameA))
            let registeredDestination = register(destination)
            record("destinationRegistration", registeredDestination)
            check("first import registered the durable URL", !registeredDestination.0 && registeredDestination.1?.code == CTFontManagerError.alreadyRegistered.rawValue && registeredDestination.1?.domain == kCTFontManagerErrorDomain as String)
        case "uppercase-cold-reload":
            try require(bytes(fonts.appendingPathComponent("User.TTF")) == bytes(sourceA), "Uppercase prior-process import fixture missing")
            manager.registerUserFonts()
            await drain()
            check("uppercase font survives cold reload", manager.userFontNames == [nameA], "\(manager.userFontNames)")
            check("uppercase cold reload registers original font", available().contains(nameA))
        case "reload-twice":
            _ = try await seed()
            manager.registerUserFonts()
            await drain()
            check("same native registration is accepted on reload", manager.userFontNames == [nameA], "\(manager.userFontNames)")
            check("reload retains native availability", available().contains(nameA))
        case "invalid-replacement", "missing-replacement", "unreadable-replacement":
            let prior = try await seed()
            let directory = root.appendingPathComponent("Input", isDirectory: true)
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            let selected = directory.appendingPathComponent("User.ttf")
            if mode == "invalid-replacement" {
                try Data("not a font\n".utf8).write(to: selected)
            } else if mode == "unreadable-replacement" {
                try fm.copyItem(at: sourceB, to: selected)
                try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: selected.path)
                try require(!fm.isReadableFile(atPath: selected.path), "Unreadable fixture was still readable")
            }
            defer {
                if mode == "unreadable-replacement" { try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: selected.path) }
            }
            let error = importError(selected)
            await drain()
            check("failed replacement reports an error", error != nil)
            preserved(prior)
        case "same-file":
            let prior = try await seed()
            let error = importError(old)
            await drain()
            check("same file import returns existing name", error == nil && observations["returnedName"] == nameA)
            preserved(prior)
        case "replace-valid", "replace-identical":
            _ = try await seed()
            let expected = mode == "replace-valid" ? sourceB : sourceA
            let expectedName = mode == "replace-valid" ? nameB : nameA
            let selected = try input(expected)
            let error = importError(selected)
            await drain()
            check("replacement returns incoming name", error == nil && observations["returnedName"] == expectedName)
            check("replacement durable bytes exact", bytes(old) == bytes(expected), digest(old))
            check("replacement original input retained", bytes(selected) == bytes(expected))
            check("replacement manager names accurate", manager.userFontNames == [expectedName], "\(manager.userFontNames)")
            check("replacement native registration available", available().contains(expectedName))
            if mode == "replace-valid" { check("displaced native registration removed", !available().contains(nameA)) }
            let registeredDestination = register(old)
            record("destinationRegistration", registeredDestination)
            check("replacement registered the durable URL", !registeredDestination.0 && registeredDestination.1?.code == CTFontManagerError.alreadyRegistered.rawValue && registeredDestination.1?.domain == kCTFontManagerErrorDomain as String)
            observations["accepted.sha256"] = digest(old)
            manager.deleteFont(named: expectedName)
            await drain()
            check("original delete uses final durable URL", error == nil && !fm.fileExists(atPath: old.path))
            check("original delete clears manager entry", error == nil && manager.userFontNames.isEmpty)
            check("original delete retains selected source", error == nil && bytes(selected) == bytes(expected))
        case "external-font-replacement":
            _ = try await seed()
            let external = try input(sourceB, named: "External.ttf", subdir: "External")
            let externalRegistration = register(external)
            record("externalRegistration", externalRegistration)
            try require(externalRegistration.0, "External fixture registration failed")
            let selected = try input(sourceB)
            let error = importError(selected)
            await drain()
            check("external same-name registration permits replacement on this host", error == nil && observations["returnedName"] == nameB)
            check("external-font replacement durable bytes exact", bytes(old) == bytes(sourceB), digest(old))
            check("external-font replacement manager names accurate", manager.userFontNames == [nameB], "\(manager.userFontNames)")
            check("external-font replacement removes displaced native registration", !available().contains(nameA))
            let registeredDestination = register(old)
            record("destinationRegistration", registeredDestination)
            check("external-font replacement registered durable URL", !registeredDestination.0 && registeredDestination.1?.code == CTFontManagerError.alreadyRegistered.rawValue && registeredDestination.1?.domain == kCTFontManagerErrorDomain as String)
            check("external font durable bytes retained", bytes(external) == bytes(sourceB))
            check("external native registration retained", available().contains(nameB))
        case "read-only-directory":
            let prior = try await seed()
            let selected = try input(sourceB)
            try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: fonts.path)
            defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fonts.path) }
            try require(!fm.isWritableFile(atPath: fonts.path), "Read-only directory fixture was writable")
            let error = importError(selected)
            await drain()
            check("read-only target reports failure", error != nil)
            preserved(prior)
        case "immutable-destination":
            let prior = try await seed()
            let selected = try input(sourceB)
            try fm.setAttributes([.immutable: true], ofItemAtPath: old.path)
            defer { try? fm.setAttributes([.immutable: false], ofItemAtPath: old.path) }
            let locked = try fm.attributesOfItem(atPath: old.path)[.immutable] as? Bool
            try require(locked == true, "Immutable destination fixture did not become immutable")
            let error = importError(selected)
            await drain()
            check("immutable target reports failure", error != nil)
            preserved(prior)
        default:
            throw FixtureError.setup("Unknown mode \(mode)")
        }
        observations["old.sha256.after"] = digest(old)
        observations["old.inode.after"] = String(describing: inode(old))
        observations["manager.names.after"] = manager.userFontNames.joined(separator: ",")
        observations["native.available.A.after"] = String(available().contains(nameA))
        observations["native.available.B.after"] = String(available().contains(nameB))
    }

    static func main() async {
        var setupError: String?
        do { try await run() } catch { setupError = String(describing: error) }
        let result = CaseEvidence(mode: mode, checks: checks, observations: observations, setupError: setupError)
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(result).write(to: URL(fileURLWithPath: CommandLine.arguments[5]))
        } catch {
            print("Evidence write failed: \(error)")
            exit(2)
        }
        let failed = checks.filter { !$0.passed }.count
        print("\(mode): \(checks.count - failed) passed, \(failed) failed, setupError=\(setupError ?? "none")")
        exit(failed == 0 && setupError == nil ? 0 : 1)
    }
}
'''

CASES = [
    "native-errors", "first-import", "uppercase-import", "uppercase-cold-reload",
    "reload-twice", "invalid-replacement", "missing-replacement",
    "unreadable-replacement", "same-file", "replace-valid", "replace-identical",
    "external-font-replacement", "read-only-directory", "immutable-destination",
]


def sha(data):
    return hashlib.sha256(data).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path, required=True)
    parser.add_argument("--cases", default=",".join(CASES))
    args = parser.parse_args()
    if platform.system() != "Darwin":
        raise SystemExit("This real CoreText component test requires macOS")
    args.output.mkdir(parents=True, exist_ok=False)
    original = (args.repo / MANAGER).read_bytes()
    text = original.decode("utf-8")
    assert text.count(ORIGINAL_LOOKUP) == 1
    assert ISOLATED_LOOKUP not in text
    compiled = text.replace(ORIGINAL_LOOKUP, ISOLATED_LOOKUP)
    assert compiled.replace(ISOLATED_LOOKUP, ORIGINAL_LOOKUP).encode("utf-8") == original
    sources = [args.output / "UserFontManager.swift", args.output / "AppLogger.swift", args.output / "FontImportControls.swift"]
    sources[0].write_text(compiled, encoding="utf-8")
    sources[1].write_bytes((args.repo / LOGGER).read_bytes())
    sources[2].write_text(DRIVER, encoding="utf-8")
    executable = args.output / "font-import-controls"
    command = [str(args.swiftc), "-swift-version", "6", "-strict-concurrency=complete", "-parse-as-library",
               "-module-cache-path", str(args.output / "module-cache"), *map(str, sources), "-o", str(executable)]
    started = time.time()
    compile_result = subprocess.run(command, capture_output=True, text=True, timeout=120)
    (args.output / "compile.stdout").write_text(compile_result.stdout)
    (args.output / "compile.stderr").write_text(compile_result.stderr)
    result = {
        "started_at": started, "platform": platform.platform(),
        "compiler": str(args.swiftc), "compiler_binary_sha256": sha(args.swiftc.resolve().read_bytes()),
        "compiler_version": subprocess.run([str(args.swiftc), "--version"], capture_output=True, text=True, check=True).stdout,
        "compile_command": command, "compile_returncode": compile_result.returncode,
        "source_sha256": {path: sha((args.repo / path).read_bytes()) for path in [MANAGER, LOGGER, *FONTS]},
        "harness_sha256": sha(pathlib.Path(__file__).read_bytes()),
        "driver_sha256": sha(DRIVER.encode()),
        "compiled_manager_sha256": sha(compiled.encode()),
        "boundary": "Exactly one Documents root lookup is substituted with argument 1; reversal is byte-exact. All original manager/CoreText/FileManager methods and full original AppLogger are compiled. No rendered glyph/cache claim.",
        "cases": [], "passed": 0, "failed": 0, "setup_errors": [],
    }
    if compile_result.returncode == 0:
        for mode in args.cases.split(","):
            assert mode in CASES
            fixture_name = "uppercase-import" if mode == "uppercase-cold-reload" else mode
            root = args.output / "fixtures" / fixture_name
            evidence = args.output / (mode + ".json")
            run = subprocess.run([str(executable), str(root), mode, str(args.repo / FONTS[0]), str(args.repo / FONTS[1]), str(evidence)],
                                 capture_output=True, text=True, timeout=30)
            (args.output / (mode + ".stdout")).write_text(run.stdout)
            (args.output / (mode + ".stderr")).write_text(run.stderr)
            item = json.loads(evidence.read_text()) if evidence.exists() else {"setupError": "Process produced no evidence", "checks": []}
            item["exit_code"] = run.returncode
            result["cases"].append(item)
            result["passed"] += sum(c["passed"] for c in item["checks"])
            result["failed"] += sum(not c["passed"] for c in item["checks"])
            if item.get("setupError"):
                result["setup_errors"].append({"mode": mode, "error": item["setupError"]})
    result["finished_at"] = time.time()
    (args.output / "RESULT.json").write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
    print(json.dumps({key: result[key] for key in ["compile_returncode", "passed", "failed", "setup_errors", "source_sha256", "finished_at"]}))
    raise SystemExit(0 if compile_result.returncode == 0 and result["failed"] == 0 and not result["setup_errors"] else 1)


if __name__ == "__main__":
    main()
