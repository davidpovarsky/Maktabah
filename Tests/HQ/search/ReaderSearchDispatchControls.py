#!/usr/bin/env python3
"""Execute the complete original Reader+iOS extension with explicit UI/storage boundaries.

The native reader, SQL and live engines are outside this component proof. Actual
locators, result model, version intent, reference resolver, highlight event and
transient search coordinator are compiled from the selected repository source.
"""
import argparse
import hashlib
import json
import pathlib
import subprocess
import sys

READER = "Source/Features/Reader/ViewModel/Extensions/Reader+iOS.swift"
SOURCES = [
    READER,
    "Source/Features/Reader/Models/ReaderHighlightEvent.swift",
    "Source/Core/SearchEngine/SearchMode.swift",
    "Source/Features/Search/Models/SearchResultItem.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/ChavrusaText/Navigation/ReaderDestinationResolver.swift",
    "Source/ChavrusaText/Search/ReaderSearchContextCoordinator.swift",
]
REFS = "Source/Sefaria/Domain/SefariaModels.swift"
HARNESS = r'''import Foundation

// Only UI/storage/provider boundaries are controlled. All methods under test
// and the Foundation models listed in INPUTS.json are original production code.
protocol CopyableResult {
    var bookTitle: String { get }
    var page: Int { get }
    var part: Int { get }
    var attributedText: NSAttributedString { get }
}
extension NSAttributedString {
    func archivedData() throws -> Data { Data(string.utf8) }
    static func unarchiveSecure(from data: Data) -> NSAttributedString? {
        String(data: data, encoding: .utf8).map(NSAttributedString.init(string:))
    }
}
extension String { func convertToArabicDigits() -> String { self } }
struct Annotation: Equatable { let contentId: Int }
struct ReaderAnnotationEvent { let annotation: Annotation }
struct TOCNode { let id: Int; let backendLocator: TextLocator? }
struct TOCBoundary {
    var nodes: [TOCNode] = []
    func findNodeById(_ id: Int) -> TOCNode? { nodes.first { $0.id == id } }
}
struct SearchBoundary { var searchMode: SearchMode = .near; var nearDistance = 7 }
struct ReaderStateBoundary {
    var selectedTextVersion: LibraryTextVersionSelection?
    var scrollPosition: Double?
    var selectedRange: NSRange?
}
@MainActor final class ReaderViewModel {
    var readerState = ReaderStateBoundary()
    var selectedTextVersion: LibraryTextVersionSelection?
    var fetchScrollPosition: (() -> Double?)?
    var fetchSelectedRange: (() -> NSRange?)?
    var targetAnnotation: Annotation?
    var annotationEvent: ReaderAnnotationEvent?
    var searchEvent: ReaderHighlightEvent?
    var searchText = ""
    var highlightTerms: [String]?
    var searchHighlightFocusLocator: TextLocator?
    var selectedSegmentLocator: TextLocator?
    var searchMode: SearchMode?
    var nearDistance = 10
    var searchViewModel = SearchBoundary()
    var tocViewModel = TOCBoundary()
    var currentContentId = 7
    var fetchedIDs: [Int] = []
    var locators: [TextLocator] = []
    var destinations: [LibraryReaderDestination] = []
    var annotationAtFetch: [Annotation?] = []
    var selectedVersionAtFetch: [LibraryTextVersionSelection?] = []
    func fetchContentById(_ id: Int) {
        fetchedIDs.append(id)
        annotationAtFetch.append(targetAnnotation)
        selectedVersionAtFetch.append(selectedTextVersion)
        currentContentId = id
    }
    func loadBackendContent(_ locator: TextLocator) { locators.append(locator) }
    func loadBackendContent(_ destination: LibraryReaderDestination) {
        destinations.append(destination)
        annotationAtFetch.append(targetAnnotation)
        selectedVersionAtFetch.append(selectedTextVersion)
    }
    func applyTextVersion(_ intent: LibraryTextVersionIntent) {
        selectedTextVersion = intent.resolved(preserving: selectedTextVersion)
    }
}

@main @MainActor enum SearchDispatchControls {
    static var results: [[String: Any]] = []
    static func check(_ name: String, _ value: Bool) {
        results.append(["name": name, "passed": value])
    }
    static func annotated(_ contentID: Int = 7) -> ReaderViewModel {
        let vm = ReaderViewModel()
        vm.targetAnnotation = Annotation(contentId: contentID)
        vm.annotationEvent = ReaderAnnotationEvent(annotation: vm.targetAnnotation!)
        vm.searchText = "old query"
        vm.highlightTerms = ["old term"]
        vm.searchMode = .contains
        vm.searchHighlightFocusLocator = TextLocator(backend: .otzaria, workKey: "book:103", position: .legacyLine(1))
        vm.selectedSegmentLocator = vm.searchHighlightFocusLocator
        return vm
    }
    static func main() throws {
        for id in [7, 42] {
            let vm = annotated()
            vm.didSelectSearch(query: "בְּרֵאשִׁית", contentId: id)
            check("search_\(id)_retires_annotation_before_fetch", vm.targetAnnotation == nil && vm.annotationAtFetch.count == 1 && vm.annotationAtFetch[0] == nil)
            check("search_\(id)_retains_exact_query_and_mode", vm.searchText == "בְּרֵאשִׁית" && vm.searchMode == .near && vm.nearDistance == 7)
            check("search_\(id)_has_single_exact_request", vm.fetchedIDs == [id] && vm.destinations.isEmpty)
            check("search_\(id)_replaces_transient_focus", vm.highlightTerms == nil && vm.searchHighlightFocusLocator == nil && vm.annotationEvent == nil)
            check("search_\(id)_publishes_search_event", vm.searchEvent?.query == "בְּרֵאשִׁית" && vm.searchEvent?.contentId == id && vm.searchEvent?.mode == .near && vm.searchEvent?.isTOC == false)
            let first = vm.searchEvent?.id
            vm.didSelectSearch(query: "בְּרֵאשִׁית", contentId: id)
            check("search_\(id)_same_query_gets_new_event", vm.searchEvent?.id != first && vm.fetchedIDs == [id, id])
        }

        for backend in [BackendID.otzaria, .sefaria, .sefariaEmbedded] {
            let locator = TextLocator(backend: backend, workKey: "Genesis", position: backend == .otzaria ? .legacyLine(20) : .canonicalRef("Genesis 2"))
            let vm = annotated()
            vm.tocViewModel.nodes = [TOCNode(id: 20, backendLocator: locator)]
            vm.didSelectTOCNode(id: 20, title: "פרק שני")
            check("toc_\(backend.rawValue)_retains_heading_event", vm.searchEvent?.query == "פרק שני" && vm.searchEvent?.contentId == 20 && vm.searchEvent?.isTOC == true)
            check("toc_\(backend.rawValue)_keeps_original_locator_route", vm.locators == [locator] && vm.fetchedIDs.isEmpty)
            check("toc_\(backend.rawValue)_clears_previous_search_and_annotation", vm.searchText.isEmpty && vm.highlightTerms == nil && vm.searchMode == nil && vm.targetAnnotation == nil && vm.annotationEvent == nil)
            let event = vm.searchEvent?.id
            vm.didSelectTOCNode(id: 20, title: "פרק שני")
            check("toc_\(backend.rawValue)_same_heading_gets_new_event", event != nil && vm.searchEvent?.id != event && vm.locators == [locator, locator])
            vm.didSelectTOCNode(id: 20, title: "")
            check("toc_\(backend.rawValue)_empty_title_has_no_event", vm.searchEvent == nil)
        }
        let legacy = annotated()
        legacy.didSelectTOCNode(id: 23, title: "Chapter 3")
        check("toc_legacy_heading_survives_plain_route", legacy.searchEvent?.isTOC == true && legacy.searchEvent?.query == "Chapter 3" && legacy.fetchedIDs == [23])
        legacy.didSelectTOCNode(id: 24)
        check("toc_plain_selection_clears_heading_event", legacy.searchEvent == nil && legacy.fetchedIDs == [23, 24])
        legacy.didSelectTOCNode(TOCNode(id: 25, backendLocator: nil))
        check("toc_node_selection_keeps_legacy_route", legacy.fetchedIDs == [23, 24, 25] && legacy.searchEvent == nil)

        // Preserve exact passage, version and backend handoff of the untouched
        // result overload. No text engine or network is run by these controls.
        for backend in [BackendID.otzaria, .sefaria, .sefariaEmbedded] {
            let vm = annotated()
            let locator = TextLocator(backend: backend, workKey: "Rashi on Genesis", position: backend == .otzaria ? .legacyLine(11) : .canonicalRef("Rashi on Genesis 1:2:3"))
            let hit = SearchResultItem(archive: "source", tableName: "content", bookId: -29, bookTitle: "רש״י", page: 1, part: 1, backendLocator: locator, highlightTerms: ["מקור", "מקור"], versionTitle: "Original edition", resultLanguage: "he")
            vm.didSelectSearch(result: hit, query: "מקור")
            let expectedSection = TextLocator(backend: backend, workKey: locator.workKey, position: backend == .otzaria ? .legacyLine(11) : .canonicalRef("Rashi on Genesis 1"))
            check("result_\(backend.rawValue)_exact_containing_section_and_focus", vm.destinations == [.init(sectionLocator: expectedSection, focusLocator: locator)] && vm.fetchedIDs.isEmpty)
            check("result_\(backend.rawValue)_preserves_terms_and_locator", vm.highlightTerms == ["מקור", "מקור"] && vm.searchHighlightFocusLocator == locator && vm.searchEvent?.contentId == -29)
            check("result_\(backend.rawValue)_retires_old_annotation", vm.targetAnnotation == nil && vm.annotationEvent == nil && vm.annotationAtFetch == [nil])
            check("result_\(backend.rawValue)_version_matches_existing_capability", vm.selectedTextVersion == (backend == .sefaria ? .init(title: "Original edition", language: "he") : nil))
        }
        let ann = annotated()
        ann.didSelectAnnotation(Annotation(contentId: 7))
        check("annotation_same_content_preserves_original_no_reload", ann.fetchedIDs.isEmpty && ann.searchEvent == nil && ann.annotationEvent?.annotation.contentId == 7)
        ann.didSelectAnnotation(Annotation(contentId: 88))
        check("annotation_other_content_preserves_original_reload", ann.fetchedIDs == [88] && ann.targetAnnotation?.contentId == 88)
        let saved = annotated()
        saved.searchEvent = ReaderHighlightEvent(query: "query")
        saved.selectedTextVersion = .init(title: "Choice", language: "he")
        saved.fetchScrollPosition = { 123 }
        saved.fetchSelectedRange = { NSRange(location: 2, length: 4) }
        saved.saveCurrentState()
        check("save_preserves_original_reader_state", saved.readerState.scrollPosition == 123 && saved.readerState.selectedRange == NSRange(location: 2, length: 4) && saved.readerState.selectedTextVersion == saved.selectedTextVersion)
        check("save_retires_events_without_deleting_persistent_target", saved.searchEvent == nil && saved.annotationEvent == nil && saved.targetAnnotation != nil)
        let data = try JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        let failed = results.filter { $0["passed"] as? Bool == false }.count
        print("SUMMARY \(results.count - failed) PASS \(failed) FAIL; UI/live engines NOT RUN")
        if failed > 0 { exit(1) }
    }
}
'''


def sha(data):
    return hashlib.sha256(data).hexdigest()


def run(args):
    repo = pathlib.Path(args.repository).resolve()
    out = pathlib.Path(args.output).resolve()
    out.mkdir(parents=True, exist_ok=False)
    stage = out / "sources"
    stage.mkdir()
    git = ["git", "-c", "safe.directory=" + str(repo), "-C", str(repo)]
    ref = args.baseline_ref if args.variant == "baseline" else "HEAD"
    head = subprocess.check_output(git + ["rev-parse", ref], text=True).strip()
    inputs = []
    for path in SOURCES + [REFS]:
        data = (repo / path).read_bytes() if args.variant == "candidate" and path == READER else subprocess.check_output(git + ["show", head + ":" + path])
        original = data
        name = pathlib.Path(path).name
        if path == REFS:
            marker = b"enum SefariaRef {"
            assert data.count(marker) == 1
            data = b"import Foundation\n" + data[data.index(marker):]
            name = "OriginalSefariaRef.swift"
        target = stage / name
        target.write_bytes(data)
        inputs.append({"path": path, "source_sha256": sha(original), "compiled_sha256": sha(data), "bytes": len(data), "complete_file": path != REFS})
    (stage / "BoundaryAndControls.swift").write_text(HARNESS)
    manifest = {"source_head": head, "variant": args.variant, "inputs": inputs, "harness_sha256": sha(HARNESS.encode()), "scope": __doc__}
    (out / "INPUTS.json").write_text(json.dumps(manifest, indent=2) + "\n")
    version = subprocess.check_output([args.swiftc, "--version"], text=True)
    result = {"variant": args.variant, "source_head": head, "toolchain": version.strip(), "manifest_sha256": sha((out / "INPUTS.json").read_bytes()), "scope": __doc__}
    command = [args.swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors", "-parse-as-library", "-module-cache-path", str(out / "ModuleCache")] + [str(p) for p in sorted(stage.glob("*.swift"))] + ["-o", str(out / "controls")]
    compile_result = subprocess.run(command, capture_output=True, text=True, timeout=120)
    (out / "compile.stdout").write_text(compile_result.stdout)
    (out / "compile.stderr").write_text(compile_result.stderr)
    result["compile_exit"] = compile_result.returncode
    if compile_result.returncode == 0:
        executed = subprocess.run([str(out / "controls")], capture_output=True, text=True, timeout=30)
        (out / "run.stdout").write_text(executed.stdout)
        (out / "run.stderr").write_text(executed.stderr)
        result["run_exit"] = executed.returncode
        result["checks"] = json.loads(executed.stdout.split("\nSUMMARY ", 1)[0])
        result["passed"] = sum(x["passed"] for x in result["checks"])
        result["failed"] = sum(not x["passed"] for x in result["checks"])
        result["binary_sha256"] = sha((out / "controls").read_bytes())
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({k: result.get(k) for k in ["variant", "source_head", "compile_exit", "run_exit", "passed", "failed"]}))
    return result.get("run_exit", 1)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repository", required=True)
    parser.add_argument("--variant", required=True, choices=["baseline", "candidate"])
    parser.add_argument("--baseline-ref", default="1642d47a25b9ea34d6743b71fad3f046654dcbc4")
    parser.add_argument("--output", required=True)
    parser.add_argument("--swiftc", required=True)
    sys.exit(run(parser.parse_args()))
