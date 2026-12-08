#!/usr/bin/env python3
"""Compile original Study contexts and the original annotation Lifetime.

The complete context/source-identity files are unchanged. The private Lifetime
declaration is extracted verbatim into a test enclosing type. Reader/token and
backend objects are explicit boundary doubles; no SwiftUI/UIKit acceptance is
claimed. A canonically equivalent commentary can change independently of the
primary reader publication, so context equality must retain its exact bytes.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import subprocess


FIXTURE = r'''import Foundation
enum BackendID: String, Hashable, Sendable {
    case otzaria, sefaria
    var displayName: String { rawValue }
}
enum Position: Hashable, Sendable {
    case legacyLine(Int)
    var description: String { String(describing: self) }
}
struct TextLocator: Hashable, Sendable {
    let backend: BackendID
    let workKey: String
    let position: Position
}
struct ReaderContentRequestToken: Equatable { let id = UUID() }
struct Book { let id: Int; let backendLocator: TextLocator? }
struct ContentCoordinator {
    var accepted: ReaderContentRequestToken
    func canApplyContent(token: ReaderContentRequestToken, currentBookLocator: TextLocator?) -> Bool {
        token == accepted && currentBookLocator != nil
    }
}
@MainActor final class ReaderViewModel {
    var currentBook: Book?
    var currentContentId = 7
    var contentText = "unchanged original primary reader"
    var hasCurrentBackendContent = true
    var loadedBackendContentToken: ReaderContentRequestToken?
    var contentLoadCoordinator: ContentCoordinator
    init() {
        let token = ReaderContentRequestToken()
        loadedBackendContentToken = token
        contentLoadCoordinator = ContentCoordinator(accepted: token)
        currentBook = Book(id: 1, backendLocator: TextLocator(backend: .otzaria,
            workKey: "book:1", position: .legacyLine(7)))
    }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var generation: UInt64 = 1
    var activeBackendID: BackendID = .otzaria
    var isTransitioning = false
}
'''

PROBE = r'''
    static func exercise(original: LibraryStudyTextContext, replacement: LibraryStudyTextContext,
                         reader: ReaderViewModel) -> [Bool] {
        let owner = Lifetime()
        owner.activate(context: original, reader: reader)
        let initial = owner.matches(context: original, reader: reader)
        let replacementAccepted = owner.matches(context: replacement, reader: reader)
        let oldAcceptedAgain = owner.matches(context: original, reader: reader)
        owner.activate(context: replacement, reader: reader)
        let oldOwnerRearmed = owner.matches(context: replacement, reader: reader)
        let fresh = Lifetime()
        fresh.activate(context: replacement, reader: reader)
        return [initial, replacementAccepted, oldAcceptedAgain, oldOwnerRearmed,
                fresh.matches(context: replacement, reader: reader)]
    }
    static func retainedPublicationChanges(context: LibraryStudyTextContext) -> [Bool] {
        let reader = ReaderViewModel()
        let tokenOwner = Lifetime()
        tokenOwner.activate(context: context, reader: reader)
        reader.loadedBackendContentToken = ReaderContentRequestToken()
        let staleToken = !tokenOwner.matches(context: context, reader: reader)
        let generationOwner = Lifetime()
        reader.loadedBackendContentToken = reader.contentLoadCoordinator.accepted
        generationOwner.activate(context: context, reader: reader)
        BackendCoordinator.shared.generation += 1
        let staleGeneration = !generationOwner.matches(context: context, reader: reader)
        let primaryOwner = Lifetime()
        primaryOwner.activate(context: context, reader: reader)
        reader.contentText += " changed"
        let stalePrimary = !primaryOwner.matches(context: context, reader: reader)
        return [staleToken, staleGeneration, stalePrimary]
    }
'''

CHECKS = r'''import Foundation
@main struct Main {
    @MainActor static func main() {
        var passed = 0, failed = 0
        func check(_ value: Bool, _ name: String) {
            if value { passed += 1; print("PASS " + name) }
            else { failed += 1; print("FAIL " + name) }
        }
        let locator = TextLocator(backend: .otzaria, workKey: "book:2", position: .legacyLine(9))
        func context(_ source: String, range: NSRange) -> LibraryStudyTextContext {
            LibraryStudyTextContext(locator: locator, title: "commentary", documentText: source,
                fragmentRange: range, readerRange: nil)
        }
        let pairs = [
            ("whole Hebrew mark order", "\u{05E9}\u{05C1}\u{05B0}x", "\u{05E9}\u{05B0}\u{05C1}x", true),
            ("whole Latin mark order", "a\u{0301}\u{0323}x", "a\u{0323}\u{0301}x", true),
            ("Hebrew change outside stable fragment", "x\u{FB2A}", "x\u{05E9}\u{05C1}", false),
            ("Arabic change outside stable fragment", "x\u{0622}", "x\u{0627}\u{0653}", false)
        ]
        for (name, before, after, whole) in pairs {
            let range = NSRange(location: 0, length: whole ? before.utf16.count : 1)
            let original = context(before, range: range)
            let replacement = context(after, range: range)
            check(before == after && !SourceTextIdentity.sameBytes(before, after), name + " canonical text differs in bytes")
            check(original.isValid && replacement.isValid, name + " original and replacement slices are valid")
            check(original != replacement, name + " exact document change changes context identity")
            check(Set([original, replacement]).count == 2, name + " set retains distinct source contexts")
            var values: [LibraryStudyTextContext: Int] = [:]
            values[original] = 1; values[replacement] = 2
            check(values[original] == 1 && values[replacement] == 2, name + " dictionary cannot replace a different source context")

            let reader = ReaderViewModel()
            let status = OriginalLifetimeProbe.exercise(original: original, replacement: replacement, reader: reader)
            check(status[0], name + " original publication activates")
            check(!status[1], name + " original Lifetime rejects changed commentary")
            check(!status[2], name + " retained old context remains retired")
            check(!status[3], name + " retired owner cannot reactivate")
            check(status[4], name + " new commentary can activate a fresh owner")
            check(reader.contentText == "unchanged original primary reader", name + " primary reader stays unchanged")

            let copy = context(String(decoding: Array(before.utf8), as: UTF8.self), range: range)
            check(copy == original && copy.hashValue == original.hashValue, name + " identical bytes retain equality and equal hash")
            check(Set([original, copy]).count == 1, name + " identical source is one set entry")
            let same = OriginalLifetimeProbe.exercise(original: original, replacement: copy, reader: reader)
            check(same.allSatisfy { $0 }, name + " same source retains original lifetime")
        }
        let original = context("original", range: NSRange(location: 0, length: 3))
        let changedFields = [
            LibraryStudyTextContext(locator: TextLocator(backend: .sefaria, workKey: "book:2", position: .legacyLine(9)),
                title: original.title, documentText: original.documentText, fragmentRange: original.fragmentRange, readerRange: nil),
            LibraryStudyTextContext(locator: locator, title: "other title", documentText: original.documentText,
                fragmentRange: original.fragmentRange, readerRange: nil),
            LibraryStudyTextContext(locator: locator, title: original.title, documentText: original.documentText,
                fragmentRange: NSRange(location: 1, length: 3), readerRange: nil),
            LibraryStudyTextContext(locator: locator, title: original.title, documentText: original.documentText,
                fragmentRange: original.fragmentRange, readerRange: NSRange(location: 7, length: 8))
        ]
        for (index, changed) in changedFields.enumerated() {
            check(original != changed, "context identity retains other field \(index)")
        }
        for (index, rejected) in OriginalLifetimeProbe.retainedPublicationChanges(context: original).enumerated() {
            check(rejected, "original token generation and primary-source fence \(index)")
        }
        print("RESULT passed=\(passed) failed=\(failed)")
        if failed > 0 { exit(1) }
    }
}
'''


def original_lifetime(source):
    marker = "    @MainActor\n    private final class Lifetime {"
    if source.count(marker) != 1:
        raise ValueError("Expected one original annotated-text Lifetime declaration")
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    for index in range(opening, len(source)):
        if source[index] == "{":
            depth += 1
        elif source[index] == "}":
            depth -= 1
            if depth == 0:
                return source[start:index + 1]
    raise ValueError("Unterminated original Lifetime")


def run(args):
    root, output = Path(args.root).resolve(), Path(args.output).resolve()
    output.mkdir(parents=True, exist_ok=False)
    context = root / "Source/LibraryBackend/StudyLayout/Actions/LibraryStudyTextContext.swift"
    identity = root / "Source/ChavrusaText/SharedOriginal/TextProcessing/SourceTextIdentity.swift"
    annotated = root / "Source/LibraryBackend/StudyLayout/Actions/LibraryStudyAnnotatedText.swift"
    lifetime = original_lifetime(annotated.read_text())
    (output / "Context.swift").write_bytes(context.read_bytes())
    (output / "SourceTextIdentity.swift").write_bytes(identity.read_bytes())
    (output / "Fixture.swift").write_text(FIXTURE)
    (output / "Lifetime.swift").write_text("import Foundation\n@MainActor enum OriginalLifetimeProbe {\n" + lifetime + PROBE + "\n}\n")
    (output / "Checks.swift").write_text(CHECKS)
    command = [args.swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors", "-parse-as-library",
               "-module-cache-path", str(output / "module-cache"),
               *[str(output / name) for name in ["Context.swift", "SourceTextIdentity.swift", "Fixture.swift", "Lifetime.swift", "Checks.swift"]],
               "-o", str(output / "checks")]
    result = {"started_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "source": {str(p.relative_to(root)): hashlib.sha256(p.read_bytes()).hexdigest() for p in [context, identity, annotated]},
              "scope": "Original entire Study context/source identity and verbatim private Lifetime; reader/token/backend boundary doubles; no SwiftUI/UIKit acceptance",
              "lifetime_sha256": hashlib.sha256(lifetime.encode()).hexdigest(),
              "fixture_sha256": hashlib.sha256(FIXTURE.encode()).hexdigest(),
              "checks_sha256": hashlib.sha256(CHECKS.encode()).hexdigest(),
              "probe_sha256": hashlib.sha256(PROBE.encode()).hexdigest(), "compiler_command": command}
    compiled = subprocess.run(command, capture_output=True, text=True, timeout=120)
    (output / "compiler.stdout").write_text(compiled.stdout)
    (output / "compiler.stderr").write_text(compiled.stderr)
    result["compiler_exit"] = compiled.returncode
    if compiled.returncode == 0:
        actual = subprocess.run([str(output / "checks")], capture_output=True, text=True, timeout=30)
        (output / "stdout").write_text(actual.stdout)
        (output / "stderr").write_text(actual.stderr)
        result.update(exit=actual.returncode, passed=sum(line.startswith("PASS ") for line in actual.stdout.splitlines()),
                      failed=sum(line.startswith("FAIL ") for line in actual.stdout.splitlines()))
        print(actual.stdout, end="")
    else:
        print(compiled.stderr)
    result["finished_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    (output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result))
    return result.get("exit", compiled.returncode)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--swiftc", default="swiftc")
    raise SystemExit(run(parser.parse_args()))
