#!/usr/bin/env python3
"""Run the original Study annotation actions with an in-memory reader and store.

The action bodies, Book annotations sheet save callback, annotations, locators,
and range and scope logic are original Swift. The fixture does not exercise
UIKit, the real database, or provider UI.
"""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess


FIXTURE = r'''import Combine
import Foundation

struct UIColor {}
enum AnnotationCreationError: Error {
    case invalidRange(location: Int, length: Int, sourceLength: Int)
}

@MainActor final class AnnotationStore {
    static let shared = AnnotationStore()
    let events = PassthroughSubject<Void, Never>()
    let repository = Repository()
    var rows: [Annotation] = []
    var writes = 0

    func loadAnnotations(bkId: Int) -> [Annotation] { rows.filter { $0.bkId == bkId } }
    func loadAnnotationById(_ id: Int64) -> Annotation? { rows.first { $0.id == id } }
    func updateAnnotation(_ value: Annotation) throws {
        guard let index = rows.firstIndex(where: { $0.id == value.id }) else {
            throw LibraryStudyAnnotationActions.stale()
        }
        rows[index] = value
        writes += 1
    }
    func addAnnotation(_ value: Annotation) throws -> Int64 { 1 }
    func clearAllCaches() {}

    struct Repository {
        func captureLocalEditorConnection() throws -> Connection { .init() }
        func transaction(_ work: () throws -> Void) throws { try work() }
    }
    struct Connection {
        let lifetime = Lifetime()
        let database = 1
    }
    struct Lifetime { func requireCurrent() throws {} }
}

enum AnnotationExchangeIdentity {
    static func registerLegacy(database: Int, annotationID: Int64, originalRecordID: String) throws -> UUID { UUID() }
}

@MainActor final class ReaderAnnotationRefreshCoordinator {
    static let shared = ReaderAnnotationRefreshCoordinator()
    func notifyAnnotationMutated() {}
}
extension Notification.Name {
    static let torahInspectorNotesDidChange = Self("studyFixtureNotesDidChange")
}

@MainActor final class CrossBackendBookIdentityIndex {
    static let shared = CrossBackendBookIdentityIndex()
    var ids: [String: Int] = [:]
    func canonicalID(for locator: TextLocator) -> Int? { ids[locator.workKey] }
}

@MainActor final class LegacyIdentityRegistry {
    static let shared = LegacyIdentityRegistry()
    var registered: [TextLocator] = []
    func id(for locator: TextLocator, title: String? = nil) throws -> Int { -1 }
    func register(title: String, for locator: TextLocator) { registered.append(locator) }
}

@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    let generation: UInt64 = 1
    var activeBackendID: BackendID = .sefaria
}

@MainActor final class OtzariaMaktabahBridge {
    static let shared = OtzariaMaktabahBridge()
    struct Unit {
        let plainText: String
        let lineAnchors: [Anchor]
    }
    struct Anchor { let lineIndex: Int; let range: NSRange }
    struct Mode { let storageValue = "unit" }
    let currentReadingUnitMode = Mode()
    func generationSnapshot() -> UInt64 { 1 }
    func cachedReadingUnit(bookId: Int, contentId: Int) -> Unit? { nil }
}

struct DraftCoordinator {
    func makeAnnotation(text: String, range: NSRange, color: UIColor, bkId: Int, contentId: Int,
                        page: Int, part: Int, diacriticsText: String, showHarakat: Bool,
                        mode: AnnotationMode, backendLocator: TextLocator) throws -> Annotation {
        .init(id: nil, bkId: bkId, contentId: contentId, range: range, rangeDiacritics: range,
              colorHex: "#FFFF00", type: mode, createdAt: 1,
              context: (text as NSString).substring(with: range), page: page, part: part,
              backendLocator: backendLocator)
    }
}

@MainActor final class ReaderViewModel {
    struct Book { let id: Int; let backendLocator: TextLocator? }
    struct Section { let locator: TextLocator }
    struct Render {
        enum Mode: String { case source }
        struct Segment { let locator: TextLocator; let range: NSRange }
        let text: String
        let renderedSegments: [Segment]
        let mode = Mode.source
    }
    var currentBook: Book?
    var backendSection: Section?
    var currentLocator: TextLocator?
    var backendRenderModel: Render?
    let currentContentId = 7
    let currentPage: Int? = 1
    let currentPart: Int? = 1
    let contentText = "ab"
    let annotationCoordinator = DraftCoordinator()
    let annotationStore = AnnotationStore.shared
    var currentAnnotations: [Annotation] = []
    var annotationReloads = 0

    func loadAnnotations() { annotationReloads += 1 }

    func publish(_ locator: TextLocator) {
        currentBook = Book(id: 37, backendLocator: locator)
        currentLocator = locator
        backendSection = .init(locator: locator)
        backendRenderModel = Render(text: contentText, renderedSegments: [
            .init(locator: locator, range: NSRange(location: 0, length: 2))
        ])
    }
}
'''


CHECKS = r'''import Foundation

@MainActor final class Checks {
    let first = TextLocator(backend: .sefaria, workKey: "R\u{00E9}sum\u{00E9}", position: .canonicalRef("Work 1:1"))
    let second = TextLocator(backend: .sefaria, workKey: "Re\u{0301}sume\u{0301}", position: .canonicalRef("Work 1:1"))
    let range = NSRange(location: 0, length: 1)
    let document = NSRange(location: 0, length: 2)
    let store = AnnotationStore.shared
    var failed = 0

    func expect(_ good: Bool, _ label: String) {
        print("\(good ? "PASS" : "FAIL") \(label)")
        if !good { failed += 1 }
    }

    func rejected(_ body: () throws -> Void) throws -> Bool {
        do { try body(); return false }
        catch is AnnotationCreationError { return true }
    }

    func context(_ locator: TextLocator, readerRange: NSRange? = nil) -> LibraryStudyTextContext {
        .init(locator: locator, title: "Title", documentText: "ab", fragmentRange: document, readerRange: readerRange)
    }

    func record(_ id: Int64, _ locator: TextLocator?, study: Bool) -> Annotation {
        let scope = LibraryStudyAnnotationScope(digest: LibraryStudyAnnotationActions.digest("ab"))!
        return .init(id: id, bkId: 37, contentId: 7, range: range, rangeDiacritics: range,
                     colorHex: "#FFFF00", type: .highlight, createdAt: 1, context: "a", page: 1, part: 1,
                     ckRecordId: study ? scope.recordID : nil, backendLocator: locator)
    }

    func load(_ rows: [Annotation]) {
        store.rows = rows
        store.writes = 0
        LibraryStudyAnnotationCatalog.shared.invalidate()
    }

    func checkBookSheet() throws {
        let reader = ReaderViewModel()
        let current = record(9, first, study: true)
        var edited = current
        edited.backendLocator = second
        edited.note = "stale sheet"
        load([current])
        expect(try rejected { try BookAnnotationsSheetUpdate.save(edited, viewModel: reader) }
               && store.writes == 0 && reader.annotationReloads == 0,
               "Book sheet rejects another work before merging with the stored record")

        load([current])
        reader.annotationReloads = 0
        edited.backendLocator = first
        edited.note = "exact sheet"
        try BookAnnotationsSheetUpdate.save(edited, viewModel: reader)
        expect(store.writes == 1 && reader.annotationReloads == 1 && store.rows.first?.note == "exact sheet"
               && store.rows.first?.rangeDiacritics == current.rangeDiacritics,
               "Book sheet same-work edit saves editable fields and retains coordinates")

        let native = TextLocator(backend: .otzaria, workKey: "book:37", position: .legacyLine(7))
        let nativeStudy = record(10, native, study: true)
        load([nativeStudy])
        edited = nativeStudy
        edited.note = "native Study"
        try BookAnnotationsSheetUpdate.save(edited, viewModel: reader)
        expect(store.writes == 1 && store.rows.first?.backendLocator == native,
               "Book sheet admits exact native Study locator")

        let unqualifiedStudy = record(11, nil, study: true)
        load([unqualifiedStudy])
        edited = unqualifiedStudy
        edited.note = "legacy Study"
        try BookAnnotationsSheetUpdate.save(edited, viewModel: reader)
        expect(store.writes == 1 && store.rows.first?.note == "legacy Study"
               && store.rows.first?.backendLocator == nil,
               "Book sheet admits a retained nil Study locator")

        let nativeLegacy = record(12, nil, study: false)
        load([nativeLegacy])
        edited = nativeLegacy
        edited.note = "legacy native"
        try BookAnnotationsSheetUpdate.save(edited, viewModel: reader)
        expect(store.writes == 1 && store.rows.first?.note == "legacy native", "ordinary native edit still saves")
    }

    func run() throws {
        expect(first == second && !SourceTextIdentity.sameBytes(first.workKey, second.workKey),
               "Swift aliases distinct provider work keys")
        CrossBackendBookIdentityIndex.shared.ids[first.workKey] = 37
        expect(CrossBackendBookIdentityIndex.shared.canonicalID(for: second) == 37,
               "both works have the same legacy book ID")
        let reader = ReaderViewModel()
        reader.publish(second)
        let current = context(second, readerRange: document)
        let stale = context(first, readerRange: document)

        expect(try rejected {
            _ = try LibraryStudyAnnotationActions.draft(context: stale, fragmentRange: range,
                                                       reader: reader, mode: .highlight, color: .init())
        }, "reader-coordinate draft rejects a distinct work")
        expect(LegacyIdentityRegistry.shared.registered.isEmpty, "stale draft does not register a title")
        let allowed = try LibraryStudyAnnotationActions.draft(context: current, fragmentRange: range,
                                                              reader: reader, mode: .highlight, color: .init())
        expect(allowed.backendLocator.map { SourceTextIdentity.sameBytes($0.workKey, second.workKey) } == true,
               "same-work draft retains the provider locator")

        load([])
        let otherPosition = TextLocator(backend: second.backend, workKey: second.workKey, position: .canonicalRef("Work 1"))
        reader.currentAnnotations = [record(1, first, study: false), record(2, otherPosition, study: false)]
        expect(LibraryStudyAnnotationActions.annotations(context: current, reader: reader).compactMap(\.id) == [2],
               "global ranges require exact work and still admit another position in that work")

        let oldStudy = record(3, first, study: true)
        let newStudy = record(4, second, study: true)
        load([oldStudy, newStudy])
        expect(LibraryStudyAnnotationActions.annotations(context: context(second), reader: reader).compactMap(\.id) == [4],
               "local ranges require the exact work")
        expect(LibraryStudyAnnotationActions.projectedSegmentAnnotations(reader: reader).compactMap(\.id) == [4],
               "reader projection excludes local records from the other work")

        load([oldStudy])
        reader.publish(first)
        expect(LibraryStudyAnnotationActions.projectedSegmentAnnotations(reader: reader).compactMap(\.id) == [3],
               "exact source populates projection cache")
        reader.publish(second)
        expect(LibraryStudyAnnotationActions.projectedSegmentAnnotations(reader: reader).isEmpty,
               "equal text on a distinct work does not reuse the projection cache")

        load([oldStudy])
        reader.publish(first)
        _ = LibraryStudyAnnotationActions.projectedSegmentAnnotations(reader: reader)
        reader.currentLocator = second
        reader.currentBook = .init(id: 37, backendLocator: second)
        expect(LibraryStudyAnnotationActions.projectedSegmentAnnotations(reader: reader).isEmpty,
               "retained render publication cannot project after navigation to the other work")
        reader.backendSection = .init(locator: second)
        expect(LibraryStudyAnnotationActions.projectedSegmentAnnotations(reader: reader).isEmpty,
               "retained render ranges cannot enter a new section publication")

        var edited = oldStudy
        edited.note = "edited"
        expect(try rejected { _ = try LibraryStudyAnnotationActions.updateProjected(edited, reader: reader) }
               && store.writes == 0, "projected edit cannot save while the distinct work is visible")
        load([oldStudy])
        reader.publish(first)
        edited.backendLocator = second
        expect(try rejected { _ = try LibraryStudyAnnotationActions.updateProjected(edited, reader: reader) }
               && store.writes == 0, "projected edit refuses changed work bytes")
        load([oldStudy])
        edited.backendLocator = first
        let accepted = try LibraryStudyAnnotationActions.updateProjected(edited, reader: reader)
        expect(accepted && store.writes == 1 && store.rows.first?.note == "edited"
               && store.rows.first?.rangeDiacritics == range, "exact projected edit preserves stored coordinates")

        load([oldStudy])
        edited.backendLocator = second
        expect(try rejected { try LibraryStudyAnnotationActions.update(edited, original: oldStudy) }
               && store.writes == 0, "direct edit refuses changed work bytes")
        load([oldStudy])
        var staleOriginal = oldStudy
        staleOriginal.backendLocator = second
        expect(try rejected { try LibraryStudyAnnotationActions.update(edited, original: staleOriginal) }
               && store.writes == 0, "direct edit refuses a stale snapshot from the other work")
        load([oldStudy])
        edited.backendLocator = first
        try LibraryStudyAnnotationActions.update(edited, original: oldStudy)
        expect(store.writes == 1, "direct exact-work edit succeeds")

        let legacy = record(5, nil, study: false)
        load([legacy])
        var legacyEdit = legacy
        legacyEdit.note = "legacy"
        try LibraryStudyAnnotationActions.update(legacyEdit, original: legacy)
        expect(store.writes == 1 && store.rows.first?.note == "legacy", "legacy nil locator still edits")

        BackendCoordinator.shared.activeBackendID = .otzaria
        reader.currentBook = .init(id: 37, backendLocator: nil)
        reader.currentLocator = nil
        let native = TextLocator(backend: .otzaria, workKey: "book:37", position: .legacyLine(7))
        let nativeDraft = try LibraryStudyAnnotationActions.draft(context: context(native, readerRange: document),
            fragmentRange: range, reader: reader, mode: .highlight, color: .init())
        expect(nativeDraft.backendLocator == native && nativeDraft.range == range, "native fallback draft retains its coordinates")
        try checkBookSheet()
    }
}

@main struct Main {
    @MainActor static func main() throws {
        let checks = Checks()
        do { try checks.run() }
        catch { print("ERROR \(error)"); exit(1) }
        if checks.failed > 0 { exit(1) }
    }
}
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--swiftc", default="swiftc")
    args = parser.parse_args()
    root, target = args.root.resolve(), args.output.resolve()
    target.mkdir(parents=True)
    actions = root / "Source/LibraryBackend/StudyLayout/Actions/LibraryStudyAnnotationActions.swift"
    context = actions.with_name("LibraryStudyTextContext.swift")
    models = root / "Source/LibraryBackend/LibraryBackendModels.swift"
    identity = root / "Source/ChavrusaText/SharedOriginal/TextProcessing/SourceTextIdentity.swift"
    annotation = root / "Source/Features/Annotations/Models/Annotation.swift"
    scope = root / "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeIdentity.swift"
    reader_view = root / "Source/Features/Reader/iOS/iOSReaderView.swift"

    original = actions.read_text()
    action_prefix = "#if os(iOS)\n"
    action_suffix = "#endif\n"
    assert original.startswith(action_prefix) and original.endswith(action_suffix)
    assert original.count("import UIKit\n") == 1
    portable = original[len(action_prefix):-len(action_suffix)].replace("import UIKit\n", "")
    locator_declarations, boundary, _ = models.read_text().partition("/// A canonical reader destination:")
    assert boundary
    scope_source = scope.read_text()
    scope_declaration = scope_source[scope_source.index("struct LibraryStudyAnnotationScope:"):]
    _, book_sheet, sheet = reader_view.read_text().partition(".sheet(isPresented: $showingBookAnnotations) {")
    sheet_header, update, update_tail = sheet.partition("onUpdate: { updated in\n")
    callback, callback_end, _ = update_tail.partition("\n                    },\n                    onDelete:")
    assert book_sheet and update and callback_end and "iOSBookAnnotationsView(" in sheet_header
    assert "LibraryStudyAnnotationActions.update(" in callback
    sheet_update = ("import Foundation\n@MainActor enum BookAnnotationsSheetUpdate {\n"
                    "    static func save(_ updated: Annotation, viewModel: ReaderViewModel) throws {\n"
                    + callback + "\n    }\n}\n")
    generated = {
        "Actions.swift": portable,
        "BookAnnotationsSheetUpdate.swift": sheet_update,
        "Locators.swift": locator_declarations,
        "Scope.swift": "import Foundation\n\n" + scope_declaration,
        "Fixture.swift": FIXTURE,
        "Checks.swift": CHECKS,
    }
    for name, contents in generated.items():
        (target / name).write_text(contents)
    binary = target / "checks"
    command = [args.swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
               "-parse-as-library", *map(str, [context, identity, annotation]),
               *(str(target / name) for name in generated), "-o", str(binary)]
    compiled = subprocess.run(command, text=True, capture_output=True, timeout=90)
    (target / "compiler.log").write_text(compiled.stdout + compiled.stderr)
    result = {
        "source_sha256": {str(path.relative_to(root)): hashlib.sha256(path.read_bytes()).hexdigest()
                          for path in [actions, context, models, identity, annotation, scope, reader_view]},
        "fixture_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        "command": command,
        "compile_exit": compiled.returncode,
    }
    if compiled.returncode == 0:
        checked = subprocess.run([str(binary)], text=True, capture_output=True, timeout=30)
        (target / "run.log").write_text(checked.stdout + checked.stderr)
        print(checked.stdout + checked.stderr, end="")
        lines = checked.stdout.splitlines()
        result.update(run_exit=checked.returncode, passed=sum(line.startswith("PASS ") for line in lines),
                      failed=sum(line.startswith("FAIL ") for line in lines))
    else:
        print(compiled.stdout + compiled.stderr, end="")
    (target / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    return result.get("run_exit", compiled.returncode)


if __name__ == "__main__":
    raise SystemExit(main())
