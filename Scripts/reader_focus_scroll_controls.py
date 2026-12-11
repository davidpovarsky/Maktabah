#!/usr/bin/env python3
"""Execute the original reader focus handler with explicit native-boundary doubles.

This is a focused behavioral/component check, not UIKit, TextKit or app acceptance.
The handler and drag callback are extracted without rewriting their bodies from
the source under test. Only UIKit/model/rendering boundaries are doubled.
"""
import argparse
import hashlib
import json
import pathlib
import subprocess


def method(text, marker):
    start = text.index(marker)
    brace = text.index("{", start)
    depth = 1
    end = brace + 1
    while depth:
        depth += (text[end] == "{") - (text[end] == "}")
        end += 1
    return text[start:end]


PRELUDE = r'''
import Foundation

struct Annotation: Equatable { let id: Int64?; let contentId: Int; let range: NSRange }
struct ReaderHighlightEvent: Equatable { var id = UUID(); var contentId: Int?; var isTOC = false }
struct ReaderAnnotationEvent: Equatable { var id = UUID(); let annotation: Annotation }
struct RequestToken { var id = UUID() }
final class LoadCoordinator { var token: RequestToken? = RequestToken(); func currentRequestToken() -> RequestToken? { token } }
final class Book { let id: Int; init(_ id: Int) { self.id = id } }
final class MockStorage { var length = 1000 }
final class MockLayoutManager { func ensureLayout(for range: NSRange) {} }
struct MockInsets { var top: Double = 0 }
struct MockRenderResult {
    var sourceText: String
    func displayedRange(forSourceRange range: NSRange) -> NSRange { range }
}
@MainActor class UIScrollView {
    var contentOffset = CGPoint.zero
    var isDragging = false
    var isTracking = false
    var isDecelerating = false
}
@MainActor final class iOSCustomIbarotTextView: UIScrollView {
    var window: Int? = 1
    var textLayoutManager: MockLayoutManager? = MockLayoutManager()
    var currentRenderResult: MockRenderResult? = MockRenderResult(sourceText: "current source")
    let textStorage = MockStorage()
    var adjustedContentInset = MockInsets()
    var safeAreaInsets = MockInsets()
    var scrolled: [NSRange] = []
    var popupCount = 0
    func scrollRangeToVisible(_ range: NSRange) { scrolled.append(range) }
    // The native geometry helper is an explicit UIKit boundary in this portable suite.
    func scrollReaderRangeToVisible(_ range: NSRange) { scrollRangeToVisible(range) }
    func setContentOffset(_ point: CGPoint, animated: Bool) { contentOffset = point }
    func displayedRange(for ann: Annotation) -> NSRange { ann.range }
    __ANNOTATION_SCROLL__
    func popupText(for ranges: [NSRange], validating isCurrent: (() -> Bool)? = nil) async {
        guard isCurrent?() ?? true else { return }
        popupCount += 1
    }
}
@MainActor final class ReaderViewModel {
    var contentLoadCoordinator = LoadCoordinator()
    var currentBook: Book? = Book(1)
    var currentContentId = 5
    var contentText = "current source"
    var selectedSegmentRange: NSRange? = NSRange(location: 100, length: 20)
    var targetAnnotation: Annotation?
    var annotationEvent: ReaderAnnotationEvent?
    var searchEvent: ReaderHighlightEvent?
}
@MainActor enum ReaderNavigationChromeScrollReporter {
    static func report(_ scrollView: UIScrollView, reader: ReaderViewModel, beginsDrag: Bool) {}
}
'''

WRAPPER = r'''
@MainActor struct iOSIbarotTextView {
    var viewModel: ReaderViewModel
    var selectedSegmentRange: NSRange? { viewModel.selectedSegmentRange }
    var targetAnnotation: Annotation? { viewModel.targetAnnotation }
    var annotationEvent: ReaderAnnotationEvent? { viewModel.annotationEvent }
    var searchEvent: ReaderHighlightEvent? { viewModel.searchEvent }
    struct Context { let coordinator: Coordinator }
    // UITextViewDelegate gives the production coordinator main-actor isolation.
    @MainActor final class Coordinator {
        var parent: iOSIbarotTextView
        var renderGeneration = 1
        var lastHandledSearchEventId: UUID?
        var lastHandledAnnotationEventId: UUID?
        var lastHandledTargetAnnotation: Annotation?
        fileprivate var segmentFocusScroll = ReaderFocusScrollState()
        var animationTask: Task<Void, Never>?
        var manualDragStartOffset: CGFloat?
        var didClearSearchForCurrentDrag = false
        init(_ parent: iOSIbarotTextView) { self.parent = parent }
        __DRAG__
    }
    func exercise(_ textView: iOSCustomIbarotTextView, _ coordinator: Coordinator, ranges: [NSRange] = []) {
        handleTargetAnnotationAndSearchHighlight(textView: textView, context: Context(coordinator: coordinator), searchRanges: ranges)
    }
    __HANDLER__
}

@MainActor final class Fixture {
    let model = ReaderViewModel()
    let textView = iOSCustomIbarotTextView()
    lazy var wrapper = iOSIbarotTextView(viewModel: model)
    lazy var coordinator = iOSIbarotTextView.Coordinator(wrapper)
    func update(ranges: [NSRange] = []) { coordinator.parent = wrapper; wrapper.exercise(textView, coordinator, ranges: ranges) }
}

@main struct Main {
    @MainActor static func main() async {
        var passed = 0; var failed = 0
        func expect(_ id: String, _ actual: Bool) {
            if actual { passed += 1 } else { failed += 1 }
            print("\(actual ? "PASS" : "FAIL") \(id)")
        }
        func drain() async { try? await Task.sleep(for: .milliseconds(20)) }
        do {
            let f = Fixture(); f.update(); await drain()
            expect("initial_segment_focus", f.textView.scrolled == [NSRange(location:100,length:20)])
            f.update(); await drain()
            expect("unrelated_update_does_not_refocus", f.textView.scrolled.count == 1)
            f.coordinator.renderGeneration += 1; f.update(); await drain()
            expect("appearance_rerender_preserves_manual_viewport", f.textView.scrolled.count == 1)
            f.model.selectedSegmentRange = NSRange(location:200,length:20); f.update(); await drain()
            expect("new_selected_segment_scrolls", f.textView.scrolled.last == NSRange(location:200,length:20))
            let count = f.textView.scrolled.count
            f.model.selectedSegmentRange = nil; f.update(); await drain()
            f.model.selectedSegmentRange = NSRange(location:200,length:20); f.update(); await drain()
            expect("clear_and_reselect_rearms", f.textView.scrolled.count == count + 1)
        }
        do {
            let f = Fixture(); f.update(); f.model.currentContentId = 9; await drain()
            expect("stale_content_does_not_scroll", f.textView.scrolled.isEmpty)
        }
        do {
            let f = Fixture(); f.update(); f.model.currentBook = Book(2); await drain()
            expect("changed_book_rejects_stale_scroll", f.textView.scrolled.isEmpty)
        }
        do {
            let f = Fixture(); f.update(); f.model.contentLoadCoordinator.token = RequestToken(); await drain()
            expect("same_content_new_request_rejects_stale_scroll", f.textView.scrolled.isEmpty)
        }
        do {
            let f = Fixture(); f.update(); f.coordinator.renderGeneration += 1; await drain()
            expect("stale_render_does_not_scroll", f.textView.scrolled.isEmpty)
            f.update(); await drain()
            expect("superseded_unconsumed_focus_retries_current_render", f.textView.scrolled.count == 1)
        }
        do {
            let f = Fixture(); f.update(); f.coordinator.parent = iOSIbarotTextView(viewModel:ReaderViewModel()); await drain()
            expect("changed_reader_owner_rejects_stale_scroll", f.textView.scrolled.isEmpty)
        }
        do {
            let f = Fixture(); f.update(); f.coordinator.scrollViewWillBeginDragging(f.textView); await drain()
            f.update(); await drain()
            expect("manual_drag_cancels_pending_and_repeat_focus", f.textView.scrolled.isEmpty)
        }
        do {
            let f = Fixture(); f.textView.window = nil; f.update(); await drain()
            expect("detached_view_not_scrolled", f.textView.scrolled.isEmpty)
            f.textView.window = 1; f.update(); await drain()
            expect("focus_waits_until_attached", f.textView.scrolled.count == 1)
        }
        do {
            let f = Fixture(); f.model.selectedSegmentRange = NSRange(location:9999,length:20); f.update(); await drain()
            expect("range_outside_rendered_text_rejected", f.textView.scrolled.isEmpty)
        }
        do {
            let f = Fixture(); f.update(); f.model.selectedSegmentRange = nil; await drain()
            expect("cleared_selection_rejects_pending_focus", f.textView.scrolled.isEmpty)
        }
        do {
            let f = Fixture(); f.update(); f.update(); await drain()
            expect("duplicate_pending_updates_scroll_once", f.textView.scrolled.count == 1)
        }
        do {
            let f = Fixture(); f.update(); f.model.contentText = "replacement source"; await drain()
            expect("unrendered_replacement_source_rejects_scroll", f.textView.scrolled.isEmpty)
        }
        do {
            let f = Fixture(); f.model.contentText = "\u{e9}"
            f.textView.currentRenderResult = MockRenderResult(sourceText: "\u{e9}")
            f.update(); f.model.contentText = "e\u{301}"; await drain()
            expect("canonical_equivalence_does_not_replace_exact_range_source", f.textView.scrolled.isEmpty)
        }
        do {
            let f = Fixture(); f.update()
            f.model.selectedSegmentRange = NSRange(location:200,length:20); f.update()
            f.model.selectedSegmentRange = NSRange(location:100,length:20); f.update(); await drain()
            expect("selection_aba_consumes_latest_ticket_only", f.textView.scrolled.count == 1)
        }
        do {
            let f = Fixture(); f.update(); await drain()
            f.model.contentLoadCoordinator.token = RequestToken(); f.update(); await drain()
            expect("new_request_can_focus_same_segment_again", f.textView.scrolled.count == 2)
        }
        do {
            let f = Fixture(); let ann = Annotation(id:1,contentId:5,range:NSRange(location:40,length:10))
            f.model.targetAnnotation = ann; f.model.annotationEvent = ReaderAnnotationEvent(annotation:ann)
            f.update(); await drain(); f.update(); await drain()
            expect("persistent_annotation_target_scrolls_once", f.textView.scrolled.count == 1)
            f.model.annotationEvent = ReaderAnnotationEvent(annotation:ann); f.update(); await drain()
            expect("explicit_annotation_reselection_scrolls_again", f.textView.scrolled.count == 2)
            f.model.annotationEvent = nil; f.update(); await drain()
            expect("saving_state_does_not_replay_persistent_annotation", f.textView.scrolled.count == 2)
        }
        do {
            let f = Fixture(); let ann = Annotation(id:2,contentId:8,range:NSRange(location:40,length:10))
            f.model.targetAnnotation = ann; f.model.annotationEvent = ReaderAnnotationEvent(annotation:ann)
            f.update(); await drain()
            expect("annotation_waits_for_its_actual_content", f.textView.scrolled.isEmpty)
        }
        do {
            let f = Fixture(); let ann = Annotation(id:2,contentId:5,range:NSRange(location:9999,length:20))
            f.model.targetAnnotation = ann; f.model.annotationEvent = ReaderAnnotationEvent(annotation:ann)
            f.update(); await drain()
            expect("annotation_outside_rendered_text_rejected", f.textView.scrolled.isEmpty)
        }
        do {
            let f = Fixture(); f.model.searchEvent = ReaderHighlightEvent(contentId:5)
            f.update(ranges:[NSRange(location:40,length:10)]); f.coordinator.renderGeneration += 1; await drain()
            expect("stale_search_render_does_not_scroll", f.textView.scrolled.isEmpty)
        }
        do {
            let f = Fixture(); f.model.searchEvent = ReaderHighlightEvent(contentId:5)
            f.update(ranges:[NSRange(location:40,length:10)]); f.model.searchEvent = nil; await drain()
            expect("cleared_search_event_does_not_scroll", f.textView.scrolled.isEmpty)
        }
        do {
            let f = Fixture(); f.model.searchEvent = ReaderHighlightEvent(contentId:5)
            f.update(ranges:[NSRange(location:40,length:10)]); await drain()
            f.update(ranges:[NSRange(location:40,length:10)]); await drain()
            expect("search_focus_is_not_replayed_as_segment_focus", f.textView.scrolled.count == 1)
        }
        do {
            let f = Fixture(); f.model.searchEvent = ReaderHighlightEvent(contentId:5)
            f.update(ranges:[NSRange(location:40,length:10)]); f.coordinator.scrollViewWillBeginDragging(f.textView); await drain()
            f.update(ranges:[NSRange(location:40,length:10)]); await drain()
            expect("manual_drag_suppresses_pending_search_focus", f.textView.scrolled.isEmpty)
        }
        print("RESULT pass=\(passed) fail=\(failed)")
        if failed > 0 { exit(1) }
    }
}
'''


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=pathlib.Path, required=True)
    parser.add_argument("--support-source", type=pathlib.Path)
    parser.add_argument("--swiftc", required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    args = parser.parse_args()
    source = args.source.read_text()
    support = (args.support_source or args.source).read_text()
    helper = support[support.index("private struct ReaderFocusScrollIdentity:"):support.index("/// SwiftUI Wrapper for iOSCustomIbarotTextView", support.index("private struct ReaderFocusScrollIdentity:"))]
    handler = method(source, "    private func handleTargetAnnotationAndSearchHighlight(")
    drag = method(source, "        func scrollViewWillBeginDragging(")
    annotation_scroll = method(source, "    func highlighAndScrollToAnns(")
    args.output.mkdir(parents=True, exist_ok=False)
    harness = PRELUDE.replace("__ANNOTATION_SCROLL__", annotation_scroll) + helper + WRAPPER.replace("__HANDLER__", handler).replace("__DRAG__", drag)
    fixture = args.output / "main.swift"
    fixture.write_text(harness)
    binary = args.output / "reader-focus-controls"
    command = [args.swiftc, "-swift-version", "6", "-parse-as-library", str(fixture), "-o", str(binary)]
    compiled = subprocess.run(command, capture_output=True, text=True, timeout=90)
    (args.output / "compile.stdout").write_text(compiled.stdout)
    (args.output / "compile.stderr").write_text(compiled.stderr)
    result = {"source_sha256": hashlib.sha256(source.encode()).hexdigest(), "handler_sha256": hashlib.sha256(handler.encode()).hexdigest(), "drag_sha256":hashlib.sha256(drag.encode()).hexdigest(), "annotation_scroll_sha256":hashlib.sha256(annotation_scroll.encode()).hexdigest(), "support_sha256":hashlib.sha256(helper.encode()).hexdigest(), "compile_exit":compiled.returncode, "command":command, "native_ui":False, "boundary_doubles":["UIKit text view and scrolling recorder", "ReaderViewModel and Book", "content request token owner", "render-range identity mapping", "annotation/search popup"]}
    if compiled.returncode == 0:
        run = subprocess.run([str(binary)], capture_output=True, text=True, timeout=30)
        (args.output / "run.stdout").write_text(run.stdout)
        (args.output / "run.stderr").write_text(run.stderr)
        result.update(run_exit=run.returncode, passed=sum(s.startswith("PASS ") for s in run.stdout.splitlines()), failed=sum(s.startswith("FAIL ") for s in run.stdout.splitlines()))
        print(run.stdout)
    else:
        print(compiled.stderr)
    (args.output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result))
    raise SystemExit(result.get("run_exit", compiled.returncode))


if __name__ == "__main__":
    main()
