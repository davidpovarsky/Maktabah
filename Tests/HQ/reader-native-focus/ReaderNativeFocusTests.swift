import XCTest
import UIKit
@testable import OtzariaReaderNativeFocus

// This suite invokes original focus methods against real UIKit and TextKit.
// It does not simulate HID input or qualify the full SwiftUI reader host.
@MainActor
final class ReaderNativeFocusTests: XCTestCase {
    @MainActor final class Fixture {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 700, height: 800))
        let root = UIViewController()
        let layout: NSTextLayoutManager
        let textView: iOSCustomIbarotTextView
        let model = ReaderViewModel()
        lazy var wrapper = iOSIbarotTextView(viewModel: model)
        lazy var coordinator = iOSIbarotTextView.Coordinator(wrapper)
        let target: NSRange

        init(rtl: Bool = false) {
            // Match makeUIView's native text-view initialization. UIKit owns
            // the TextKit graph and its viewport delegate in the real reader.
            textView = iOSCustomIbarotTextView(frame: CGRect(x: 30, y: 60, width: 600, height: 420), textContainer: nil)
            guard let nativeLayout = textView.textLayoutManager else {
                preconditionFailure("The original reader requires a native TextKit 2 view")
            }
            layout = nativeLayout
            let lines = (0..<240).map { i in rtl ? "שורה \(i) — מקור פירוש ועוגן בטקסט המקורי" : "Line \(i) — original source commentary and text anchor" }
            let source = lines.joined(separator: "\n")
            target = (source as NSString).range(of: lines[145])
            model.contentText = source
            model.selectedSegmentRange = target
            textView.currentRenderResult = IdentityRenderMapping(sourceText: source)
            let paragraph = NSMutableParagraphStyle()
            paragraph.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
            textView.attributedText = NSAttributedString(string: source, attributes: [.font: UIFont.systemFont(ofSize: 22), .paragraphStyle: paragraph])
            textView.isEditable = false
            textView.isSelectable = true
            textView.isScrollEnabled = true
            textView.contentInsetAdjustmentBehavior = .always
            textView.textContainerInset = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
            textView.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
            window.rootViewController = root
            root.view.addSubview(textView)
            window.makeKeyAndVisible()
            textView.delegate = coordinator
            root.view.layoutIfNeeded()
            layout.ensureFullDocumentLayout()
            textView.layoutIfNeeded()
        }
        func update() {
            coordinator.parent = wrapper
            wrapper.exercise(textView, coordinator)
        }
        func close() {
            coordinator.animationTask?.cancel()
            textView.delegate = nil
            window.isHidden = true
            textView.removeFromSuperview()
            window.rootViewController = nil
        }
    }

    private func settle() async {
        try? await Task.sleep(for: .milliseconds(350))
    }

    private func ready(_ f: Fixture) async throws {
        // UIKit publishes a newly attached view's geometry on its own layout
        // turn. Establish real text and target geometry before testing focus.
        await settle()
        let position = try XCTUnwrap(f.textView.position(from: f.textView.beginningOfDocument, offset: f.target.location))
        for _ in 0..<10 {
            f.root.view.layoutIfNeeded()
            f.layout.ensureFullDocumentLayout()
            f.textView.layoutIfNeeded()
            if f.textView.contentSize.height > f.textView.bounds.height * 2,
               f.textView.caretRect(for: position).minY > 100 { break }
            try? await Task.sleep(for: .milliseconds(50))
        }
        let caret = f.textView.caretRect(for: position)
        let metrics: [String: Any] = [
            "windowAttached": f.textView.window != nil,
            "windowScene": f.window.windowScene != nil,
            "windowHidden": f.window.isHidden,
            "windowSceneActive": f.window.windowScene?.activationState == .foregroundActive,
            "isScrollEnabled": f.textView.isScrollEnabled,
            "insetTop": f.textView.adjustedContentInset.top,
            "insetBottom": f.textView.adjustedContentInset.bottom,
            "textLength": f.textView.textStorage.length,
            "contentHeight": f.textView.contentSize.height,
            "viewportHeight": f.textView.bounds.height,
            "targetCaretY": caret.minY,
            "nativeTextKit2": f.textView.textLayoutManager === f.layout
        ]
        let attachment = XCTAttachment(data: try JSONSerialization.data(withJSONObject: metrics, options: [.sortedKeys]), uniformTypeIdentifier: "public.json")
        attachment.name = "native-layout-precondition"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertGreaterThan(f.textView.contentSize.height, f.textView.bounds.height * 2)
        XCTAssertGreaterThan(caret.minY, 100, "The selected original text must have a real native layout below the viewport")
        f.textView.setContentOffset(.zero, animated: false)
    }

    private func waitForNativeFocus(_ f: Fixture) async {
        // Native scrolling can animate. Wait for observed offset, bounded to
        // two seconds; the following assertions still require actual movement.
        for _ in 0..<40 {
            if f.textView.contentOffset.y > 100 { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    func testNativeViewportSurvivesRepeatedUpdatesAfterManualDrag() async throws {
        let f = Fixture()
        defer { f.close() }
        try await ready(f)
        XCTAssertNotNil(f.textView.window)
        XCTAssertTrue(f.textView.textLayoutManager === f.layout, "Exercise the actual TextKit2 instance")
        let identity = ObjectIdentifier(f.textView)
        f.update()
        await waitForNativeFocus(f)
        XCTAssertEqual(f.textView.scrollRequests, [f.target])
        XCTAssertGreaterThan(f.textView.contentOffset.y, 100, "The native focus must actually scroll the long document")
        let focused = f.textView.contentOffset.y
        f.coordinator.scrollViewWillBeginDragging(f.textView)
        f.textView.setContentOffset(CGPoint(x: 0, y: focused + 180), animated: false)
        await settle()
        let moved = f.textView.contentOffset.y
        XCTAssertGreaterThan(moved - focused, 100, "Establish a different real viewport")
        f.update()
        f.coordinator.renderGeneration += 1
        f.update()
        await settle()
        XCTAssertEqual(f.textView.scrollRequests.count, 1, "Repeated SwiftUI/render updates must not replay the completed focus")
        XCTAssertEqual(f.textView.contentOffset.y, moved, accuracy: 1)
        XCTAssertEqual(ObjectIdentifier(f.textView), identity)
        XCTAssertTrue(f.textView.textLayoutManager === f.layout)
    }

    func testNativeRTLAndLTRSelectionsScrollOnceAndRearmForNewRange() async throws {
        for rtl in [false, true] {
            let f = Fixture(rtl: rtl)
            defer { f.close() }
            try await ready(f)
            f.update()
            await waitForNativeFocus(f)
            XCTAssertGreaterThan(f.textView.contentOffset.y, 100)
            XCTAssertEqual(f.textView.scrollRequests.count, 1)
            let next = NSRange(location: f.target.location + f.target.length + 1, length: 12)
            f.model.selectedSegmentRange = next
            f.update()
            await settle()
            XCTAssertEqual(f.textView.scrollRequests, [f.target, next])
            XCTAssertTrue(f.textView.textLayoutManager === f.layout)
        }
    }

    func testQueuedFocusCannotScrollReplacedNativeContent() async throws {
        let f = Fixture()
        defer { f.close() }
        try await ready(f)
        f.update()
        f.model.currentContentId += 1
        f.model.contentLoadCoordinator.token = RequestToken()
        f.model.contentText = "A different native document"
        f.textView.currentRenderResult = IdentityRenderMapping(sourceText: f.model.contentText)
        f.textView.text = f.model.contentText
        await settle()
        XCTAssertTrue(f.textView.scrollRequests.isEmpty)
        XCTAssertEqual(f.textView.contentOffset.y, 0, accuracy: 1)
    }

    func testDetachedNativeWindowRetainsUnconsumedFocusUntilAttachment() async throws {
        let f = Fixture()
        defer { f.close() }
        try await ready(f)
        f.textView.removeFromSuperview()
        XCTAssertNil(f.textView.window)
        f.update()
        await settle()
        XCTAssertTrue(f.textView.scrollRequests.isEmpty)
        f.root.view.addSubview(f.textView)
        f.root.view.layoutIfNeeded()
        f.update()
        await waitForNativeFocus(f)
        XCTAssertEqual(f.textView.scrollRequests, [f.target])
        XCTAssertGreaterThan(f.textView.contentOffset.y, 100)
    }

    func testPersistentAnnotationDoesNotReplayNativeScrollOnRefresh() async throws {
        let f = Fixture()
        defer { f.close() }
        try await ready(f)
        f.model.selectedSegmentRange = nil
        f.model.targetAnnotation = Annotation(id: 14, contentId: 5, range: f.target)
        f.update()
        await waitForNativeFocus(f)
        XCTAssertEqual(f.textView.scrollRequests, [f.target])
        XCTAssertGreaterThan(f.textView.contentOffset.y, 100)
        f.textView.setContentOffset(CGPoint(x: 0, y: f.textView.contentOffset.y + 180), animated: false)
        let moved = f.textView.contentOffset.y
        f.update()
        await settle()
        XCTAssertEqual(f.textView.scrollRequests.count, 1)
        XCTAssertEqual(f.textView.contentOffset.y, moved, accuracy: 1)
    }

    func testInvalidAnnotationNeverReachesNativeScrollAPI() async throws {
        let f = Fixture()
        defer { f.close() }
        try await ready(f)
        f.model.selectedSegmentRange = nil
        let invalid = Annotation(id: 14, contentId: 5, range: NSRange(location: f.textView.textStorage.length + 4, length: 9))
        await f.textView.highlighAndScrollToAnns(invalid)
        XCTAssertTrue(f.textView.scrollRequests.isEmpty)
        XCTAssertTrue(f.textView.textLayoutManager === f.layout)
    }
}
