#!/usr/bin/env python3
"""Exercise original font deletion with actual CoreText and disposable files.

Compile complete original UserFontManager, AppLogger and ArabicFont. The only
manager adaptation is a reversible Documents-root substitution. Execute the
verbatim original ViewOptions Delete callback in an explicit receiver whose
font setter records requests; no SwiftUI rendering, TextViewState/UserDefaults,
notification delivery, glyph cache, application or device acceptance is claimed.
The repository's unchanged SIL Open Font License fonts seed each fresh process.
"""

import argparse
import hashlib
import json
import os
import pathlib
import platform
import signal
import subprocess
import time

MANAGER = "Source/UI/iOS/Managers/UserFontManager.swift"
VIEW = "Source/Features/Reader/iOS/ViewOptionsView.swift"
LOGGER = "Source/Core/Configuration/AppLogger.swift"
ARABIC = "Source/Core/Configuration/Typhography/ArabicFont.swift"
FONTS = [
    "Source/Core/Configuration/Typhography/Fonts/Lateef-Regular.ttf",
    "Source/Core/Configuration/Typhography/Fonts/ScheherazadeNew-Regular.ttf",
]
INPUTS = [MANAGER, VIEW, LOGGER, ARABIC, *FONTS]
ORIGINAL_LOOKUP = "let urls = fileManager.urls(for: .documentDirectory, in: .userDomainMask)"
ISOLATED_LOOKUP = "let urls = [URL(fileURLWithPath: CommandLine.arguments[1])]"

RECEIVER = r'''import Foundation

// This receiver records the original callback's setter requests only. It does
// not replace or claim execution of TextViewState, defaults or notifications.
@MainActor final class FontChoiceReceiver {
    var fontName: String
    var requests: [String] = []
    init(_ name: String) { fontName = name }
    func setFont(_ name: String) {
        requests.append(name)
        fontName = name
    }
}

@MainActor final class OriginalDeleteAction {
    var state: FontChoiceReceiver
    let userFontManager = UserFontManager.shared
    var fontToDelete: String
    var importErrorMessage = ""
    var showImportError = false
    init(fontName: String, deleting: String) {
        state = FontChoiceReceiver(fontName)
        fontToDelete = deleting
    }
    func invoke() {
@DELETE_BODY@
    }
}
'''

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
struct FontDeleteControls {
    static let fm = FileManager.default
    static var checks: [Check] = []
    static var observations: [String: String] = [:]
    static var root: URL { URL(fileURLWithPath: CommandLine.arguments[1]) }
    static var mode: String { CommandLine.arguments[2] }
    static var source: URL { URL(fileURLWithPath: CommandLine.arguments[3]) }
    static var otherSource: URL { URL(fileURLWithPath: CommandLine.arguments[4]) }
    static var fonts: URL { root.appendingPathComponent("CustomFonts", isDirectory: true) }
    static var old: URL { fonts.appendingPathComponent("User.ttf") }
    static var unrelated: URL { root.appendingPathComponent("Unrelated.ttf") }
    static let name = "Lateef-Regular"
    static let unknown = "OTZ-fixture-unknown-font"
    static let otherChoice = "OTZ-fixture-unrelated-choice"
    static var fallback: String { ArabicFont.kfgqpcUthmanTahaNaskh.rawValue }

    static func check(_ name: String, _ passed: Bool, _ detail: String = "") {
        checks.append(Check(name: name, passed: passed, detail: detail))
    }
    static func require(_ value: Bool, _ message: String) throws {
        if !value { throw FixtureError.setup(message) }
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
    static func drain() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
    static func unregister(_ url: URL, key: String) -> Bool {
        var error: Unmanaged<CFError>?
        let accepted = CTFontManagerUnregisterFontsForURL(url as CFURL, .process, &error)
        let nativeError = error?.takeRetainedValue()
        let ns = nativeError.map { $0 as Error as NSError }
        observations[key] = "accepted=\(accepted) domain=\(ns?.domain ?? "none") code=\(ns?.code ?? 0)"
        return accepted
    }
    static func delete(_ font: String, key: String) {
        // Any records the original Void result and the candidate Result without
        // altering either production body or selecting a substitute algorithm.
        let result: Any = UserFontManager.shared.deleteFont(named: font)
        if let result = result as? Result<Void, Error> {
            switch result {
            case .success:
                observations[key] = "success"
            case .failure(let error):
                let ns = error as NSError
                observations[key] = "failure"
                observations[key + ".domain"] = ns.domain
                observations[key + ".code"] = String(ns.code)
                observations[key + ".description"] = ns.localizedDescription
                if let cause = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
                    observations[key + ".underlying"] = "\(cause.domain):\(cause.code):\(cause.localizedDescription)"
                }
            }
        } else {
            observations[key] = "original Void; no result contract"
        }
    }
    static func seed() async throws -> (Data, UInt64) {
        try require(getuid() != 0, "Permission fixtures require an ordinary user")
        try require(!available().contains(name), "Font already available before this isolated registration")
        try fm.createDirectory(at: fonts, withIntermediateDirectories: true)
        try fm.copyItem(at: source, to: old)
        try fm.copyItem(at: otherSource, to: unrelated)
        UserFontManager.shared.registerUserFonts()
        await drain()
        try require(UserFontManager.shared.userFontNames == [name], "Original registerUserFonts seed failed")
        try require(available().contains(name), "Original process registration is unavailable")
        guard let data = bytes(old), let number = inode(old) else {
            throw FixtureError.setup("Missing original seed bytes or inode")
        }
        observations["before.sha256"] = digest(old)
        observations["before.inode"] = String(number)
        return (data, number)
    }
    static func preserved(_ seed: (Data, UInt64), label: String) {
        check(label + " durable bytes retained", bytes(old) == seed.0, digest(old))
        check(label + " inode retained", inode(old) == seed.1, String(describing: inode(old)))
        check(label + " original name retained", UserFontManager.shared.userFontNames == [name],
              "\(UserFontManager.shared.userFontNames)")
        check(label + " native process registration available", available().contains(name))
    }
    static func deleted(_ label: String) {
        check(label + " durable file removed", !fm.fileExists(atPath: old.path))
        check(label + " original name removed", UserFontManager.shared.userFontNames.isEmpty,
              "\(UserFontManager.shared.userFontNames)")
        check(label + " native process registration removed", !available().contains(name))
    }
    static func installBlocker(_ immutable: Bool) throws {
        if immutable {
            try fm.setAttributes([.immutable: true], ofItemAtPath: old.path)
            try require(try fm.attributesOfItem(atPath: old.path)[.immutable] as? Bool == true,
                        "The disposable file is not immutable")
        } else {
            try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: fonts.path)
            try require(!fm.isWritableFile(atPath: fonts.path), "The disposable directory is still writable")
        }
    }
    static func removeBlocker(_ immutable: Bool) throws {
        if immutable {
            try fm.setAttributes([.immutable: false], ofItemAtPath: old.path)
        } else {
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fonts.path)
        }
    }
    static func recordAction(_ action: OriginalDeleteAction, key: String) {
        observations[key + ".font"] = action.state.fontName
        observations[key + ".requests"] = action.state.requests.joined(separator: "|")
        observations[key + ".pending"] = action.fontToDelete
        observations[key + ".alert"] = String(action.showImportError)
        observations[key + ".message"] = action.importErrorMessage
    }

    static func run() async throws {
        let prior = try await seed()
        switch mode {
        case "manager-delete":
            delete(name, key: "delete")
            await drain()
            deleted("ordinary deletion")
        case "manager-immutable", "manager-unwritable-directory":
            let immutable = mode == "manager-immutable"
            try installBlocker(immutable)
            defer { try? removeBlocker(immutable) }
            delete(name, key: "blocked.delete")
            await drain()
            preserved(prior, label: "failed deletion")
            try removeBlocker(immutable)
            delete(name, key: "retry.delete")
            await drain()
            deleted("same original manager retry")
        case "manager-not-registered":
            try require(unregister(old, key: "external.unregister"), "Original seed could not be unregistered")
            try require(!available().contains(name), "Explicit unregistration did not take effect")
            // Observe the real symbolic native error without changing registration.
            var error: Unmanaged<CFError>?
            let again = CTFontManagerUnregisterFontsForURL(old as CFURL, .process, &error)
            let nativeError = error?.takeRetainedValue()
            let ns = nativeError.map { $0 as Error as NSError }
            observations["native.absent"] = "accepted=\(again) domain=\(ns?.domain ?? "none") code=\(ns?.code ?? 0)"
            try require(!again && ns?.domain == kCTFontManagerErrorDomain as String
                        && ns?.code == CTFontManagerError.notRegistered.rawValue,
                        "This host did not produce the real notRegistered condition")
            delete(name, key: "delete")
            await drain()
            deleted("already unregistered deletion")
        case "manager-missing-name":
            delete(unknown, key: "delete")
            await drain()
            preserved(prior, label: "unknown managed name")
        case "manager-missing-file":
            try require(unregister(old, key: "external.unregister"), "Seed unregister before external file removal failed")
            try fm.removeItem(at: old)
            delete(name, key: "missing.delete")
            await drain()
            check("missing file is not recreated", !fm.fileExists(atPath: old.path))
            check("missing file refusal retains original bookkeeping", UserFontManager.shared.userFontNames == [name],
                  "\(UserFontManager.shared.userFontNames)")
            check("missing file remains unregistered", !available().contains(name))
            // An external recovery restores only this disposable file. Retry must
            // use the original retained manager URL without reloading its mapping.
            try fm.copyItem(at: source, to: old)
            delete(name, key: "recovered.retry")
            await drain()
            deleted("recovered missing-file retry")
        case "action-delete-selected", "action-delete-unselected":
            let selected = mode == "action-delete-selected"
            let action = OriginalDeleteAction(fontName: selected ? name : otherChoice, deleting: name)
            action.invoke()
            await drain()
            recordAction(action, key: "action")
            deleted("original callback deletion")
            check("successful callback clears pending choice", action.fontToDelete.isEmpty)
            check("successful callback retains existing alert state", !action.showImportError && action.importErrorMessage.isEmpty)
            check("successful callback preserves selected-font policy", action.state.fontName == (selected ? fallback : otherChoice))
            check("successful callback requests only original fallback", action.state.requests == (selected ? [fallback] : []),
                  "\(action.state.requests)")
        case "action-immutable-selected", "action-unwritable-unselected":
            let selected = mode == "action-immutable-selected"
            let action = OriginalDeleteAction(fontName: selected ? name : otherChoice, deleting: name)
            try installBlocker(selected)
            defer { try? removeBlocker(selected) }
            action.invoke()
            await drain()
            recordAction(action, key: "blocked.action")
            preserved(prior, label: "failed original callback")
            check("failed callback retains pending choice", action.fontToDelete == name)
            check("failed callback presents existing error", action.showImportError && !action.importErrorMessage.isEmpty,
                  action.importErrorMessage)
            check("failed callback restores original selected choice", action.state.fontName == (selected ? name : otherChoice))
            check("failed callback preserves fallback then restoration requests",
                  action.state.requests == (selected ? [fallback, name] : []), "\(action.state.requests)")
            try removeBlocker(selected)
            // The user dismissing the existing alert is an explicit receiver
            // boundary; the same retained Delete choice is then invoked again.
            action.showImportError = false
            action.invoke()
            await drain()
            recordAction(action, key: "retry.action")
            deleted("same original callback retry")
            check("successful retry clears pending choice", action.fontToDelete.isEmpty)
            check("successful retry does not present another error", !action.showImportError)
            check("successful retry applies original selected-font policy", action.state.fontName == (selected ? fallback : otherChoice))
            check("successful retry has exact setter request sequence",
                  action.state.requests == (selected ? [fallback, name, fallback] : []), "\(action.state.requests)")
        case "action-missing-name":
            let action = OriginalDeleteAction(fontName: unknown, deleting: unknown)
            action.invoke()
            await drain()
            recordAction(action, key: "action")
            preserved(prior, label: "unknown callback target")
            check("unknown callback retains pending choice", action.fontToDelete == unknown)
            check("unknown callback reports error", action.showImportError && !action.importErrorMessage.isEmpty)
            check("unknown callback restores original choice", action.state.fontName == unknown)
            check("unknown callback requests fallback then restoration", action.state.requests == [fallback, unknown],
                  "\(action.state.requests)")
        default:
            throw FixtureError.setup("Unknown case \(mode)")
        }
        check("unrelated file remains byte-exact", bytes(unrelated) == bytes(otherSource))
        check("licensed input font remains byte-exact", bytes(source) == prior.0)
        observations["after.sha256"] = digest(old)
        observations["after.inode"] = String(describing: inode(old))
        observations["after.names"] = UserFontManager.shared.userFontNames.joined(separator: "|")
        observations["after.nativeAvailable"] = String(available().contains(name))
    }
    static func main() async {
        var setupError: String?
        do { try await run() } catch { setupError = String(describing: error) }
        let evidence = CaseEvidence(mode: mode, checks: checks, observations: observations, setupError: setupError)
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(evidence).write(to: URL(fileURLWithPath: CommandLine.arguments[5]))
        } catch {
            print("Could not write evidence: \(error)")
            exit(2)
        }
        let failed = checks.filter { !$0.passed }.count
        print("\(mode): \(checks.count - failed) PASS / \(failed) FAIL; setupError=\(setupError ?? "none")")
        exit(failed == 0 && setupError == nil ? 0 : 1)
    }
}
'''

CASES = [
    "manager-delete", "manager-immutable", "manager-unwritable-directory",
    "manager-not-registered", "manager-missing-name", "manager-missing-file",
    "action-delete-selected", "action-delete-unselected",
    "action-immutable-selected", "action-unwritable-unselected", "action-missing-name",
]


def sha(data):
    return hashlib.sha256(data).hexdigest()


def run_owned(command, timeout):
    child = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                             text=True, start_new_session=True)
    timed_out = False
    try:
        stdout, stderr = child.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        timed_out = True
        os.killpg(child.pid, signal.SIGTERM)
        try:
            stdout, stderr = child.communicate(timeout=5)
        except subprocess.TimeoutExpired:
            os.killpg(child.pid, signal.SIGKILL)
            stdout, stderr = child.communicate(timeout=5)
    return {"exit_code": child.returncode, "stdout": stdout, "stderr": stderr,
            "timed_out": timed_out, "owned_pid": child.pid}


def extract_callback(source):
    start = "Button(role: .destructive, action: {"
    end = "                            }) {"
    assert source.count(start) == 1
    first = source.index(start) + len(start)
    last = source.index(end, first)
    body = source[first:last]
    assert "userFontManager.deleteFont(named: fontToDelete)" in body
    return body


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path, required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        raise SystemExit("The original CoreText component requires macOS")
    args.output.mkdir(parents=True, exist_ok=False)
    originals = {path: (args.repo / path).read_bytes() for path in INPUTS}
    manager = originals[MANAGER].decode()
    assert manager.count(ORIGINAL_LOOKUP) == 1 and ISOLATED_LOOKUP not in manager
    isolated = manager.replace(ORIGINAL_LOOKUP, ISOLATED_LOOKUP)
    assert isolated.replace(ISOLATED_LOOKUP, ORIGINAL_LOOKUP).encode() == originals[MANAGER]
    callback = extract_callback(originals[VIEW].decode())
    receiver = RECEIVER.replace("@DELETE_BODY@", callback)
    assert receiver.replace(callback, "@DELETE_BODY@", 1) == RECEIVER
    for path, data in originals.items():
        target = args.output / "original" / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    generated = {
        "UserFontManager.swift": isolated,
        "AppLogger.swift": originals[LOGGER].decode(),
        "ArabicFont.swift": originals[ARABIC].decode(),
        "OriginalDeleteAction.swift": receiver,
        "FontDeleteControls.swift": DRIVER,
    }
    for name, content in generated.items():
        (args.output / name).write_text(content)
    (args.output / "OriginalDeleteCallback.swift.txt").write_text(callback)
    (args.output / "ReceiverTemplate.swift.txt").write_text(RECEIVER)
    executable = args.output / "font-delete-controls"
    compiler = args.swiftc.absolute()
    command = [str(compiler), "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
               "-parse-as-library", "-module-cache-path", str(args.output / "module-cache"),
               *[str(args.output / name) for name in generated], "-o", str(executable)]
    result = {
        "started_at": time.time(), "platform": platform.platform(),
        "compiler": str(compiler), "compiler_binary_sha256": sha(compiler.resolve().read_bytes()),
        "compiler_version": subprocess.run([str(compiler), "--version"], capture_output=True,
                                           text=True, check=True).stdout,
        "compile_command": command,
        "source_sha256": {p: sha(data) for p, data in originals.items()},
        "harness_sha256": sha(pathlib.Path(__file__).read_bytes()),
        "driver_sha256": sha(DRIVER.encode()), "receiver_template_sha256": sha(RECEIVER.encode()),
        "callback_sha256": sha(callback.encode()),
        "compiled_source_sha256": {p: sha(data.encode()) for p, data in generated.items()},
        "boundary": (
            "Three complete original production files: UserFontManager/AppLogger/ArabicFont. "
            "The compiled manager has exactly one reversible Documents-root substitution. "
            "The sole original ViewOptions Delete callback is extracted verbatim into a declared "
            "font-choice/error-state receiver. Its setFont records requests only; it is not "
            "TextViewState, UserDefaults, notifications, SwiftUI rendering or a native button. "
            "Real FileManager/CoreText operate only on newly created fixture files and process "
            "registrations; both licensed repository font inputs are unchanged. "
            "No glyph/cache, application/device, package/SDK or broad-suite acceptance."
        ),
        "cases": [], "passed": 0, "failed": 0, "setup_errors": [],
    }
    compiled = run_owned(command, 120)
    result["compile_returncode"] = compiled["exit_code"]
    result["compile_timed_out"] = compiled["timed_out"]
    (args.output / "compile.stdout").write_text(compiled["stdout"])
    (args.output / "compile.stderr").write_text(compiled["stderr"])
    if compiled["exit_code"] == 0:
        for mode in CASES:
            root = args.output / "fixtures" / mode
            evidence = args.output / (mode + ".json")
            run = run_owned([str(executable), str(root), mode, str(args.repo / FONTS[0]),
                             str(args.repo / FONTS[1]), str(evidence)], 25)
            (args.output / (mode + ".stdout")).write_text(run["stdout"])
            (args.output / (mode + ".stderr")).write_text(run["stderr"])
            item = json.loads(evidence.read_text()) if evidence.is_file() else {
                "mode": mode, "setupError": "No child evidence", "checks": [],
            }
            item["exit_code"] = run["exit_code"]
            item["timed_out"] = run["timed_out"]
            result["cases"].append(item)
            result["passed"] += sum(check["passed"] for check in item["checks"])
            result["failed"] += sum(not check["passed"] for check in item["checks"])
            if item.get("setupError"):
                result["setup_errors"].append({"mode": mode, "error": item["setupError"]})
    result["source_sha256_after"] = {p: sha((args.repo / p).read_bytes()) for p in INPUTS}
    result["inputs_unchanged"] = result["source_sha256_after"] == result["source_sha256"]
    result["finished_at"] = time.time()
    (args.output / "RESULT.json").write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
    print(json.dumps({key: result[key] for key in [
        "compile_returncode", "passed", "failed", "setup_errors", "inputs_unchanged", "finished_at",
    ]}))
    success = (result["compile_returncode"] == 0 and not result["compile_timed_out"]
               and result["failed"] == 0 and not result["setup_errors"] and result["inputs_unchanged"]
               and len(result["cases"]) == len(CASES)
               and all(case["exit_code"] == 0 and not case["timed_out"] for case in result["cases"]))
    raise SystemExit(0 if success else 1)


if __name__ == "__main__":
    main()
