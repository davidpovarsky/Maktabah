#!/usr/bin/env python3
"""Run the original Study controller against explicit reader/provider doubles.

The whole production controller is compiled unchanged except for its outer iOS
conditional. SourceTextIdentity is the original implementation. This validates
controller source/range ownership and asynchronous publication fences; it does
not validate UIKit rendering, real providers, or whole-app acceptance.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import subprocess


FIXTURE = r'''import Foundation

enum BackendID: String, Codable, Sendable { case otzaria, sefaria }
enum Position: Hashable, Codable, Sendable {
    case legacyLine(Int)
    case canonicalRef(String)
    var description: String {
        switch self {
        case .legacyLine(let value): return "line:\(value)"
        case .canonicalRef(let value): return value
        }
    }
}
struct TextLocator: Hashable, Codable, Sendable {
    let backend: BackendID
    let workKey: String
    let position: Position
    var persistenceKey: String {
        let positionKey: String
        switch position {
        case .legacyLine(let value): positionKey = "line:\(value)"
        case .canonicalRef(let value): positionKey = "ref:\(value)"
        }
        return "\(backend.rawValue)|\(workKey)|\(positionKey)"
    }
}
struct TextVersion: Sendable { let title: String; let language: String }
struct ContentToken: Sendable { let id: UUID }
struct ContentLoadCoordinator { var token: ContentToken?; func currentRequestToken() -> ContentToken? { token } }
enum ReaderState { case ready, error(String) }
enum ReaderTextMode: String { case source, both }
struct Book { var id = 1; var backendLocator: TextLocator? }
struct Segment: Sendable { let locator: TextLocator; var heRef: String?; let sourceText: String; var translation: String? }
struct LibraryTextSection: Sendable { let locator: TextLocator; let segments: [Segment] }
struct RenderedSegment { let locator: TextLocator; let range: NSRange }
struct RenderModel { let text: String; let renderedSegments: [RenderedSegment] }
struct OtzariaLineAnchor: Sendable { let lineIndex: Int; let range: NSRange }
struct OtzariaReadingUnit: Sendable { let plainText: String; let lineAnchors: [OtzariaLineAnchor] }
struct LibraryStudyLayoutPreferences {
    var entrySourceCharacterIndex: Int?
    var activeSourceLocator: TextLocator?
    var selectedGroupIDs: [String]?
}
@MainActor final class ReaderViewModel {
    var currentLocator: TextLocator?
    var currentBook: Book?
    var selectedTextVersion: TextVersion?
    var contentLoadCoordinator = ContentLoadCoordinator()
    var loadedBackendContentToken: ContentToken?
    var state: ReaderState = .ready
    var currentContentId = 0
    var currentReaderTextMode: ReaderTextMode = .source
    var contentText = ""
    var hasCurrentBackendContent = true
    var studyLayoutPreferences = LibraryStudyLayoutPreferences()
    var backendRenderModel: RenderModel?
    var backendSection: LibraryTextSection?
    var searchHighlightFocusLocator: TextLocator?
    var selectedSegmentLocator: TextLocator?
    var otzariaSelectedLineAnchor: OtzariaLineAnchor?
    var needsScrollRestore = false
}
enum LibraryBackendError: Error { case invalidResponse(String) }
enum LibraryPresentationPolicy {
    static func text(source: String, translation: String?, mode: ReaderTextMode) -> String { source }
}
struct LibraryStudyLink {
    struct Source {
        var heCollectiveTitle: String?; var collectiveTitle: String?; var heRef: String?
        let displayRef: String; let category: String
    }
    let groupID: String; let source: Source; let isCommentary: Bool
}
struct LibraryStudyGraph {
    var links: [LibraryStudyLink] = []
    func orderedLinks(for locator: TextLocator, groups: [String]) -> [LibraryStudyLink] { [] }
}
struct LibraryStudyPresentationIndex {
    init(graph: LibraryStudyGraph, sourceLocators: [TextLocator]) {}
    func displayedLinks(for locator: TextLocator, groups: [String]) -> [LibraryStudyLink] { [] }
    func hasDisplayedLinks(for locator: TextLocator, groups: [String]) -> Bool { false }
    func paneTarget(for locator: TextLocator?, groups: [String]) -> String? { nil }
}
@MainActor final class LibraryStudyRepository {
    var graphCalls = 0
    var onGraph: (() async throws -> Void)?
    func invalidate() {}
    func graph(for section: LibraryTextSection, sourceVersion: TextVersion?) async throws -> LibraryStudyGraph {
        graphCalls += 1
        try await onGraph?()
        return LibraryStudyGraph()
    }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var generation = 1
    var sectionValue: LibraryTextSection!
    var onSection: (() async throws -> Void)?
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        try await onSection?(); return sectionValue
    }
    func section(at locator: TextLocator, version: TextVersion) async throws -> LibraryTextSection {
        try await section(at: locator)
    }
}
// Only the explicit native-provider double crosses Task.detached. Its mutable
// fixture is protected by this lock; no production concurrency setting changes.
final class OtzariaMaktabahBridge: @unchecked Sendable {
    static let shared = OtzariaMaktabahBridge()
    let currentReadingUnitMode = 0
    private let lock = NSLock()
    private var unit: OtzariaReadingUnit?
    func setUnit(_ value: OtzariaReadingUnit?) { lock.withLock { unit = value } }
    func getFirstReadingUnit(bookId: Int, mode: Int) -> OtzariaReadingUnit? { lock.withLock { unit } }
    func getReadingUnit(bookId: Int, containingLineIndex: Int, mode: Int) -> OtzariaReadingUnit? { lock.withLock { unit } }
}
enum LibraryStudyTextRanges {
    static func sameBytes(_ lhs: String, _ rhs: String) -> Bool { SourceTextIdentity.sameBytes(lhs, rhs) }
}
'''


CHECKS = r'''import Foundation

@MainActor final class Checks {
    var passed = 0, failed = 0
    func check(_ value: @autoclosure () -> Bool, _ name: String) {
        if value() { passed += 1; print("PASS " + name) }
        else { failed += 1; print("FAIL " + name) }
    }
    let locator = TextLocator(backend: .otzaria, workKey: "book:1", position: .legacyLine(1))
    func makeReader(_ text: String, mappedText: String? = nil, range: NSRange? = nil,
                    locator: TextLocator? = nil) -> ReaderViewModel {
        let locator = locator ?? self.locator
        let reader = ReaderViewModel()
        reader.currentLocator = locator
        reader.currentBook = Book(backendLocator: locator)
        reader.contentText = text
        reader.backendSection = LibraryTextSection(locator: locator,
            segments: [Segment(locator: locator, sourceText: "x")])
        reader.backendRenderModel = RenderModel(text: mappedText ?? text,
            renderedSegments: [RenderedSegment(locator: locator,
                range: range ?? NSRange(location: text.utf16.count - 1, length: 1))])
        return reader
    }

    func checkWorkKeyOwnership() async {
        let first = TextLocator(backend: .sefaria, workKey: "R\u{00E9}sum\u{00E9}", position: .canonicalRef("Witness 1:1"))
        let second = TextLocator(backend: .sefaria, workKey: "Re\u{0301}sume\u{0301}", position: .canonicalRef("Witness 1:1"))
        check(first == second && !SourceTextIdentity.sameBytes(first.workKey, second.workKey),
              "distinct provider work keys can compare equally as Swift locators")

        let reader = makeReader("αx", locator: first)
        let updated = makeReader("αx", locator: second)
        let model = LibraryStudyLayoutController()
        await model.load(reader)
        let firstKey = LibraryStudyLayoutController.key(for: reader)
        reader.currentLocator = updated.currentLocator
        reader.currentBook = updated.currentBook
        reader.backendSection = updated.backendSection
        reader.backendRenderModel = updated.backendRenderModel
        check(LibraryStudyLayoutController.key(for: reader) != firstKey, "distinct work key wakes the Study task")
        check(!model.isCurrent(reader), "same text across distinct works retires the previous Study publication")
        await model.load(reader)
        check(model.repository.graphCalls == 2, "distinct work key fetches its own graph")
        check(model.blocks.first.map { SourceTextIdentity.sameBytes($0.locator.workKey, second.workKey) } == true,
              "Study shows blocks of the newly opened work")
        check(reader.studyLayoutPreferences.activeSourceLocator.map {
            SourceTextIdentity.sameBytes($0.workKey, second.workKey)
        } == true, "distinct work key cannot retain the previous active locator")

        // Search focus and a render range may come from an older publication
        // even when the current work has byte-identical displayed text.
        updated.searchHighlightFocusLocator = first
        updated.backendRenderModel = RenderModel(text: updated.contentText,
            renderedSegments: [RenderedSegment(locator: first, range: NSRange(location: 0, length: 1))])
        let mapped = LibraryStudyLayoutController()
        await mapped.load(updated)
        check(mapped.blocks.first?.readerRange == nil && mapped.blocks.first?.text == "x",
              "a distinct work cannot donate an otherwise valid range")
        check(updated.studyLayoutPreferences.activeSourceLocator.map {
            SourceTextIdentity.sameBytes($0.workKey, second.workKey)
        } == true, "stale search focus cannot select a canonically equivalent work")
        updated.studyLayoutPreferences.activeSourceLocator = first
        mapped.restoreOriginalReader(updated)
        check(!updated.needsScrollRestore && updated.selectedSegmentLocator == nil,
              "returning to Book refuses an active locator from a distinct work")

        let pending = makeReader("αx", locator: first)
        let lateGraph = LibraryStudyLayoutController()
        lateGraph.repository.onGraph = { pending.currentLocator = second }
        await lateGraph.load(pending)
        check(lateGraph.graph == nil && !lateGraph.isCurrent(pending),
              "late graph for a distinct work cannot be published")
    }

    func run() async {
        await checkWorkKeyOwnership()
        let pairs = [
            ("Hebrew", "\u{FB2A}x", "\u{05E9}\u{05C1}x"),
            ("Arabic", "\u{0622}x", "\u{0627}\u{0653}x"),
            ("Latin", "\u{00E9}x", "e\u{0301}x"),
            ("Reordered Hebrew marks", "\u{05E9}\u{05C1}\u{05B0}x", "\u{05E9}\u{05B0}\u{05C1}x")
        ]
        for (name, old, new) in pairs {
            check(old == new && old.hashValue == new.hashValue, name + " original String equality/hash normalize source")
            check(!SourceTextIdentity.sameBytes(old, new), name + " actual source bytes differ")
            let reader = makeReader(old)
            let model = LibraryStudyLayoutController()
            let initialKey = LibraryStudyLayoutController.key(for: reader)
            await model.load(reader)
            check(model.blocks.first?.readerRange == NSRange(location: old.utf16.count - 1, length: 1), name + " original exact map admitted")
            check(model.graph != nil && model.repository.graphCalls == 1, name + " initial graph loads once")
            reader.contentText = new
            reader.backendRenderModel = RenderModel(text: new,
                renderedSegments: [RenderedSegment(locator: locator, range: NSRange(location: new.utf16.count - 1, length: 1))])
            check(LibraryStudyLayoutController.key(for: reader) != initialKey, name + " exact byte change wakes existing task key")
            check(!model.isCurrent(reader), name + " old controller cannot publish into changed bytes")
            await model.load(reader)
            check(model.repository.graphCalls == 2, name + " changed source does not reuse old graph cache")
            check(SourceTextIdentity.sameBytes(model.sourceText, new), name + " controller retains new exact source")
            check(model.blocks.first?.readerRange == NSRange(location: new.utf16.count - 1, length: 1), name + " UTF16 map rebuilt for new source")
            check(model.blocks.first?.text == "x", name + " mapped segment remains original text")

            let mismatched = makeReader(new, mappedText: old, range: NSRange(location: old.utf16.count - 1, length: 1))
            let badMap = LibraryStudyLayoutController()
            await badMap.load(mismatched)
            check(badMap.blocks.first?.readerRange == nil, name + " canonically equal render model cannot donate ranges")
            check(badMap.blocks.first?.text == "x", name + " mismatch uses original segment fallback")

            let nativeReader = makeReader(new)
            nativeReader.backendRenderModel = nil
            OtzariaMaktabahBridge.shared.setUnit(.init(plainText: old,
                lineAnchors: [.init(lineIndex: 1, range: NSRange(location: old.utf16.count - 1, length: 1))]))
            let nativeModel = LibraryStudyLayoutController()
            await nativeModel.load(nativeReader)
            check(nativeModel.blocks.first?.readerRange == nil, name + " canonically equal native unit cannot donate ranges")
            check(nativeModel.blocks.first?.text == "x", name + " native mismatch retains original segment fallback")
            OtzariaMaktabahBridge.shared.setUnit(.init(plainText: new,
                lineAnchors: [.init(lineIndex: 1, range: NSRange(location: new.utf16.count - 1, length: 1))]))
            let exactNative = LibraryStudyLayoutController()
            await exactNative.load(nativeReader)
            check(exactNative.blocks.first?.readerRange == NSRange(location: new.utf16.count - 1, length: 1), name + " exact native source remains admitted")

            let sectionReader = makeReader(old)
            BackendCoordinator.shared.sectionValue = sectionReader.backendSection
            sectionReader.backendSection = nil
            BackendCoordinator.shared.onSection = { sectionReader.contentText = new }
            let afterSection = LibraryStudyLayoutController()
            await afterSection.load(sectionReader)
            check(afterSection.blocks.isEmpty && afterSection.graph == nil, name + " changed source after section await cannot publish")
            BackendCoordinator.shared.onSection = nil

            let graphReader = makeReader(old)
            let afterGraph = LibraryStudyLayoutController()
            afterGraph.repository.onGraph = { graphReader.contentText = new }
            await afterGraph.load(graphReader)
            check(afterGraph.graph == nil && !afterGraph.isCurrent(graphReader), name + " changed source after graph await cannot publish")

            let errorReader = makeReader(old)
            let afterError = LibraryStudyLayoutController()
            afterError.repository.onGraph = {
                errorReader.contentText = new
                throw LibraryBackendError.invalidResponse("old graph failure")
            }
            await afterError.load(errorReader)
            check(afterError.linksError == nil, name + " old graph failure cannot overwrite new source")
        }

        // A backend reload can start a new request for exactly the same source.
        // Finish that retry before the first provider returns its late error.
        let retryReader = makeReader("אבx")
        let retryModel = LibraryStudyLayoutController()
        retryModel.repository.onGraph = {
            retryModel.repository.onGraph = nil
            retryModel.retry()
            await retryModel.load(retryReader)
            throw LibraryBackendError.invalidResponse("retired graph")
        }
        await retryModel.load(retryReader)
        check(retryModel.repository.graphCalls == 2 && retryModel.graph != nil, "same-source retry loaded a fresh graph")
        check(retryModel.linksError == nil, "late graph failure cannot obscure successful retry")

        let sectionReader = makeReader("אבx")
        BackendCoordinator.shared.sectionValue = sectionReader.backendSection
        sectionReader.backendSection = nil
        let sectionModel = LibraryStudyLayoutController()
        BackendCoordinator.shared.onSection = {
            BackendCoordinator.shared.onSection = nil
            sectionModel.retry()
            await sectionModel.load(sectionReader)
            throw LibraryBackendError.invalidResponse("retired section")
        }
        await sectionModel.load(sectionReader)
        check(sectionModel.graph != nil && !sectionModel.blocks.isEmpty, "same-source retry loaded a fresh section")
        check(sectionModel.error == nil, "late section failure cannot obscure successful retry")

        let staleGraphModel = LibraryStudyLayoutController()
        staleGraphModel.repository.onGraph = {
            staleGraphModel.repository.onGraph = {
                throw LibraryBackendError.invalidResponse("latest graph unavailable")
            }
            staleGraphModel.retry()
            await staleGraphModel.load(retryReader)
        }
        await staleGraphModel.load(retryReader)
        check(staleGraphModel.repository.graphCalls == 2 && staleGraphModel.linksError != nil, "latest graph error remains visible")
        check(staleGraphModel.graph == nil, "late graph success cannot republish retired links")

        let staleSectionModel = LibraryStudyLayoutController()
        BackendCoordinator.shared.onSection = {
            BackendCoordinator.shared.onSection = nil
            staleSectionModel.retry()
            await staleSectionModel.load(sectionReader)
        }
        await staleSectionModel.load(sectionReader)
        check(staleSectionModel.graph != nil, "latest section still displays its graph")
        check(staleSectionModel.repository.graphCalls == 1, "late section success cannot trigger a duplicate graph fetch")

        let reader = makeReader("אבx")
        let model = LibraryStudyLayoutController()
        await model.load(reader)
        let originalKey = LibraryStudyLayoutController.key(for: reader)
        reader.contentText = String(decoding: Array(reader.contentText.utf8), as: UTF8.self)
        reader.studyLayoutPreferences.entrySourceCharacterIndex = 2
        await model.load(reader)
        check(model.isCurrent(reader) && LibraryStudyLayoutController.key(for: reader) == originalKey, "identical bytes retain task/current identity")
        check(model.repository.graphCalls == 1, "identical source retains existing cache")
        check(reader.studyLayoutPreferences.entrySourceCharacterIndex == nil && reader.studyLayoutPreferences.activeSourceLocator == locator, "cached reentry consumes native viewport snapshot")
        model.restoreOriginalReader(reader)
        check(reader.needsScrollRestore && reader.selectedSegmentLocator == locator, "current exact source still restores original reader")
        BackendCoordinator.shared.generation += 1
        check(!model.isCurrent(reader), "generation change still retires controller")
        await model.load(reader)
        check(model.repository.graphCalls == 2 && model.isCurrent(reader), "generation change loads new original graph")
        reader.selectedTextVersion = .init(title: "edition", language: "he")
        check(!model.isCurrent(reader), "edition change still retires controller")
        reader.selectedTextVersion = nil
        reader.contentLoadCoordinator.token = .init(id: UUID())
        check(!model.isCurrent(reader), "content request token still retires controller")
        reader.contentLoadCoordinator.token = nil
        reader.hasCurrentBackendContent = false
        check(!model.isCurrent(reader), "readiness change still retires controller")
        reader.hasCurrentBackendContent = true
        reader.contentText = "different"
        check(!model.isCurrent(reader), "ordinary text change still retires controller")
        print("RESULT passed=\(passed) failed=\(failed)")
    }
}
@main struct Main {
    @MainActor static func main() async {
        let checks = Checks(); await checks.run()
        if checks.failed > 0 { exit(1) }
    }
}
'''


def run(args):
    root = Path(args.root).resolve()
    output = Path(args.output).resolve()
    output.mkdir(parents=True, exist_ok=False)
    controller = root / "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift"
    identity = root / "Source/ChavrusaText/SharedOriginal/TextProcessing/SourceTextIdentity.swift"
    original = controller.read_text()
    if not original.startswith("#if os(iOS)\n") or not original.endswith("#endif\n"):
        raise ValueError("Expected exactly the original outer iOS conditional")
    portable = original[len("#if os(iOS)\n"):-len("#endif\n")]
    (output / "Controller.swift").write_text(portable)
    (output / "SourceTextIdentity.swift").write_bytes(identity.read_bytes())
    (output / "Fixture.swift").write_text(FIXTURE)
    (output / "Checks.swift").write_text(CHECKS)
    binary = output / "checks"
    command = [args.swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors", "-parse-as-library",
               str(output / "Controller.swift"), str(output / "SourceTextIdentity.swift"), str(output / "Fixture.swift"),
               str(output / "Checks.swift"), "-o", str(binary)]
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    compile_result = subprocess.run(command, capture_output=True, text=True, timeout=120)
    (output / "compiler.stdout").write_text(compile_result.stdout)
    (output / "compiler.stderr").write_text(compile_result.stderr)
    result = {"started_at": started, "source": {str(p.relative_to(root)): hashlib.sha256(p.read_bytes()).hexdigest() for p in [controller, identity]},
              "scope": "Whole original Study controller with explicit reader/provider boundary doubles; no UIKit/real-provider/app claim",
              "transformation": "Remove only outer #if os(iOS)/#endif; all production declarations and bodies unchanged",
              "compiler_command": command, "compiler_exit": compile_result.returncode,
              "fixture_sha256": hashlib.sha256(FIXTURE.encode()).hexdigest(), "checks_sha256": hashlib.sha256(CHECKS.encode()).hexdigest()}
    if compile_result.returncode == 0:
        actual = subprocess.run([str(binary)], capture_output=True, text=True, timeout=30)
        (output / "stdout").write_text(actual.stdout)
        (output / "stderr").write_text(actual.stderr)
        lines = actual.stdout.splitlines()
        result.update(exit=actual.returncode, passed=sum(x.startswith("PASS ") for x in lines), failed=sum(x.startswith("FAIL ") for x in lines))
        print(actual.stdout, end="")
    else:
        print(compile_result.stderr)
    result["finished_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    (output / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(result, ensure_ascii=False))
    return result.get("exit", compile_result.returncode)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True)
    parser.add_argument("--output", required=True)
    parser.add_argument("--swiftc", default="swiftc")
    raise SystemExit(run(parser.parse_args()))
