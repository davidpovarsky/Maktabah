#!/usr/bin/env python3
"""Build a bounded Apple XCTest package from exact reader production methods.

UIKit, UIWindow, UITextView, NSTextStorage, NSTextLayoutManager and scrolling
are real. Reader/provider models, range mapping and popup presentation are
explicit test doubles. This package cannot qualify the full app or Study22.
"""
import argparse
import hashlib
import json
import pathlib


def region(text, marker):
    start = text.index(marker)
    brace = text.index("{", start)
    end, depth = brace + 1, 1
    while depth:
        depth += (text[end] == "{") - (text[end] == "}")
        end += 1
    return text[start:end]


PRELUDE = r'''
import UIKit

// Explicit model/mapping/popup boundaries. No UIKit or TextKit API is doubled.
struct Annotation: Equatable { let id: Int64?; let contentId: Int; let range: NSRange }
struct ReaderHighlightEvent: Equatable { var id = UUID(); var contentId: Int?; var isTOC = false }
struct ReaderAnnotationEvent: Equatable { var id = UUID(); let annotation: Annotation }
struct RequestToken { var id = UUID() }
final class LoadCoordinator { var token: RequestToken? = RequestToken(); func currentRequestToken() -> RequestToken? { token } }
final class Book { let id: Int; init(_ id: Int) { self.id = id } }
struct IdentityRenderMapping {
    var sourceText: String
    func displayedRange(forSourceRange range: NSRange) -> NSRange { range }
}
@MainActor final class ReaderViewModel {
    var contentLoadCoordinator = LoadCoordinator()
    var currentBook: Book? = Book(1)
    var currentContentId = 5
    var contentText = ""
    var selectedSegmentRange: NSRange?
    var targetAnnotation: Annotation?
    var annotationEvent: ReaderAnnotationEvent?
    var searchEvent: ReaderHighlightEvent?
}
@MainActor enum ReaderNavigationChromeScrollReporter {
    static func report(_ scrollView: UIScrollView, reader: ReaderViewModel, beginsDrag: Bool) {}
}
@MainActor class NativeFocusTextView: UITextView {
    var currentRenderResult: IdentityRenderMapping?
    func displayedRange(for ann: Annotation) -> NSRange { ann.range }
    func popupText(for ranges: [NSRange], validating isCurrent: (() -> Bool)? = nil) async {
        // Popup compositing is outside this native scroll check.
    }
    __NATIVE_SCROLL_HELPER__
    __ANNOTATION_SCROLL__
}

@MainActor final class iOSCustomIbarotTextView: NativeFocusTextView {
    private(set) var scrollRequests: [NSRange] = []
    __SCROLL_OBSERVER__
}

__TEXTKIT_EXTENSION__
__PRODUCTION_STATE__

@MainActor struct iOSIbarotTextView {
    var viewModel: ReaderViewModel
    var selectedSegmentRange: NSRange? { viewModel.selectedSegmentRange }
    var targetAnnotation: Annotation? { viewModel.targetAnnotation }
    var annotationEvent: ReaderAnnotationEvent? { viewModel.annotationEvent }
    var searchEvent: ReaderHighlightEvent? { viewModel.searchEvent }
    struct Context { let coordinator: Coordinator }
    @MainActor final class Coordinator: NSObject, UITextViewDelegate {
        var parent: iOSIbarotTextView
        var renderGeneration = 1
        var lastHandledSearchEventId: UUID?
        var lastHandledAnnotationEventId: UUID?
        var lastHandledTargetAnnotation: Annotation?
        __FOCUS_PROPERTY__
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
'''

PACKAGE = '''// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "OtzariaReaderNativeFocus",
    platforms: [.iOS(.v17)],
    products: [.library(name: "OtzariaReaderNativeFocus", targets: ["OtzariaReaderNativeFocus"])],
    targets: [
        .target(name: "OtzariaReaderNativeFocus"),
        .testTarget(name: "OtzariaReaderNativeFocusTests", dependencies: ["OtzariaReaderNativeFocus"])
    ]
)
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--wrapper", type=pathlib.Path, required=True)
    parser.add_argument("--text-storage", type=pathlib.Path, required=True)
    parser.add_argument("--tests", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    args = parser.parse_args()
    wrapper = args.wrapper.read_text()
    storage = args.text_storage.read_text()
    pieces = {
        "__HANDLER__": region(wrapper, "private func handleTargetAnnotationAndSearchHighlight("),
        "__DRAG__": region(wrapper, "func scrollViewWillBeginDragging("),
        "__ANNOTATION_SCROLL__": region(wrapper, "func highlighAndScrollToAnns("),
        "__TEXTKIT_EXTENSION__": region(storage, "extension NSTextLayoutManager {"),
    }
    state = ""
    if "private struct ReaderFocusScrollIdentity" in wrapper:
        state = region(wrapper, "private struct ReaderFocusScrollIdentity") + "\n\n" + region(wrapper, "private struct ReaderFocusScrollState")
    pieces["__PRODUCTION_STATE__"] = state
    pieces["__FOCUS_PROPERTY__"] = "fileprivate var segmentFocusScroll = ReaderFocusScrollState()" if state else ""
    helper_marker = "func scrollReaderRangeToVisible("
    has_native_helper = helper_marker in wrapper
    pieces["__NATIVE_SCROLL_HELPER__"] = region(wrapper, helper_marker) if has_native_helper else ""
    observed_method = "scrollReaderRangeToVisible" if has_native_helper else "scrollRangeToVisible"
    pieces["__SCROLL_OBSERVER__"] = f'''override func {observed_method}(_ range: NSRange) {{
        scrollRequests.append(range)
        super.{observed_method}(range)
    }}'''
    generated = PRELUDE
    for marker, value in pieces.items():
        assert marker in generated
        generated = generated.replace(marker, value)
    target = args.output / "Sources/OtzariaReaderNativeFocus/ExactProductionFocus.swift"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(generated)
    test = args.output / "Tests/OtzariaReaderNativeFocusTests/ReaderNativeFocusTests.swift"
    test.parent.mkdir(parents=True, exist_ok=True)
    test.write_bytes(args.tests.read_bytes())
    (args.output / "Package.swift").write_text(PACKAGE)
    inputs = args.output / "inputs"
    inputs.mkdir(exist_ok=True)
    (inputs / "iOSIbarotTextView.swift").write_bytes(args.wrapper.read_bytes())
    (inputs / "TextStorage.swift").write_bytes(args.text_storage.read_bytes())
    generated_files = [target, test, args.output / "Package.swift", inputs / "iOSIbarotTextView.swift", inputs / "TextStorage.swift"]
    if has_native_helper:
        caret_source = args.tests.with_name("NativeRangeGeometryTests.swift")
        caret_test = test.with_name(caret_source.name)
        caret_test.write_bytes(caret_source.read_bytes())
        generated_files.append(caret_test)
    manifest = {
        "scope": "Real UIKit/TextKit scroll component; explicit model/mapping/popup doubles; no app/Study22 credit",
        "input_sha256": {"wrapper": hashlib.sha256(args.wrapper.read_bytes()).hexdigest(),
                          "text_storage": hashlib.sha256(args.text_storage.read_bytes()).hexdigest()},
        "exact_region_sha256": {key: hashlib.sha256(value.encode()).hexdigest() for key, value in pieces.items()},
        "files": {str(p.relative_to(args.output)): hashlib.sha256(p.read_bytes()).hexdigest()
                  for p in generated_files}
    }
    (args.output / "SOURCE-MANIFEST.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(json.dumps({"output": str(args.output), "input_sha256": manifest["input_sha256"]}))


if __name__ == "__main__":
    main()
