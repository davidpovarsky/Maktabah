import XCTest
import UIKit
import CryptoKit
@testable import OtzariaReaderNativeFocus

// Diagnostic for the unresolved package-host initial-focus failure. There is
// no production callback, scroll override or range-mapping double on this view.
@MainActor
final class NativeScrollAPIProbeTests: XCTestCase {
    func testPlainNativeRangeAndRectScrollingFromIdenticalGeometry() async throws {
        let fixture = ReaderNativeFocusTests.Fixture()
        let view = UITextView(frame: fixture.textView.frame, textContainer: nil)
        defer {
            view.removeFromSuperview()
            fixture.close()
        }
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = true
        view.semanticContentAttribute = .forceLeftToRight
        view.contentInsetAdjustmentBehavior = .always
        view.textContainerInset = fixture.textView.textContainerInset
        view.attributedText = fixture.textView.attributedText
        fixture.textView.removeFromSuperview()
        fixture.root.view.addSubview(view)

        let layout = try XCTUnwrap(view.textLayoutManager)
        try await Task.sleep(for: .milliseconds(350))
        fixture.root.view.layoutIfNeeded()
        layout.ensureFullDocumentLayout()
        view.layoutIfNeeded()
        let beginning = try XCTUnwrap(view.position(from: view.beginningOfDocument, offset: fixture.target.location))
        let end = try XCTUnwrap(view.position(from: beginning, offset: fixture.target.length))
        let textRange = try XCTUnwrap(view.textRange(from: beginning, to: end))
        let caret = view.caretRect(for: beginning)
        let rect = view.firstRect(for: textRange)
        XCTAssertTrue(view.window === fixture.window)
        XCTAssertEqual(fixture.window.windowScene?.activationState, .foregroundActive)
        XCTAssertGreaterThan(view.contentSize.height, view.bounds.height * 2)
        XCTAssertGreaterThan(caret.minY, 100)
        XCTAssertGreaterThan(rect.minY, 100)
        XCTAssertGreaterThan(rect.height, 0)

        view.setContentOffset(.zero, animated: false)
        let beforeRange = view.contentOffset.y
        view.scrollRangeToVisible(fixture.target)
        for _ in 0..<40 {
            if view.contentOffset.y > 100 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        let afterRange = view.contentOffset.y

        view.setContentOffset(.zero, animated: false)
        let beforeRect = view.contentOffset.y
        view.scrollRectToVisible(rect, animated: false)
        try await Task.sleep(for: .milliseconds(350))
        let afterRect = view.contentOffset.y
        let sourceHash = SHA256.hash(data: Data(view.text.utf8)).map { String(format: "%02x", $0) }.joined()
        let metrics: [String: Any] = [
            "viewClass": NSStringFromClass(type(of: view)),
            "sourceUTF8SHA256": sourceHash,
            "sourceUTF16Length": view.textStorage.length,
            "targetLocation": fixture.target.location,
            "targetLength": fixture.target.length,
            "nativeTextKit2Retained": view.textLayoutManager === layout,
            "foregroundScene": fixture.window.windowScene?.activationState == .foregroundActive,
            "windowAttached": view.window === fixture.window,
            "scrollEnabled": view.isScrollEnabled,
            "contentHeight": view.contentSize.height,
            "viewportHeight": view.bounds.height,
            "targetCaretY": caret.minY,
            "targetRect": [rect.minX, rect.minY, rect.width, rect.height],
            "beforeRange": beforeRange,
            "afterRange": afterRange,
            "beforeRect": beforeRect,
            "afterRect": afterRect
        ]
        let data = try JSONSerialization.data(withJSONObject: metrics, options: [.sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "plain-uikit-range-versus-rect"
        attachment.lifetime = .keepAlways
        add(attachment)
        print("NATIVE_SCROLL_API_PROBE " + String(decoding: data, as: UTF8.self))
        XCTAssertEqual(beforeRange, 0, accuracy: 1)
        XCTAssertEqual(beforeRect, 0, accuracy: 1)
        XCTAssertGreaterThan(afterRange, 100, "Unmodified UITextView.scrollRangeToVisible must move to the laid-out target")
        XCTAssertGreaterThan(afterRect, 100, "Native scrollRectToVisible must move to the same measured target")
        XCTAssertTrue(view.textLayoutManager === layout)
    }
}
