import XCTest
import UIKit
@testable import OtzariaReaderNativeFocus

@MainActor
final class NativeRangeGeometryTests: XCTestCase {
    func testNativeHelperPreservesCaretFocusAndRejectsInvalidBounds() async throws {
        let fixture = ReaderNativeFocusTests.Fixture()
        defer { fixture.close() }
        try await Task.sleep(for: .milliseconds(350))
        fixture.root.view.layoutIfNeeded()
        fixture.layout.ensureFullDocumentLayout()
        fixture.textView.layoutIfNeeded()
        let position = try XCTUnwrap(fixture.textView.position(from: fixture.textView.beginningOfDocument, offset: fixture.target.location))
        XCTAssertGreaterThan(fixture.textView.caretRect(for: position).minY, 100)

        fixture.textView.scrollReaderRangeToVisible(NSRange(location: fixture.target.location, length: 0))
        try await Task.sleep(for: .milliseconds(350))
        let focused = fixture.textView.contentOffset.y
        XCTAssertGreaterThan(focused, 100, "A valid empty range retains native caret navigation")

        fixture.textView.scrollReaderRangeToVisible(NSRange(location: fixture.textView.textStorage.length, length: 0))
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertGreaterThan(fixture.textView.contentOffset.y, focused, "The end-of-document caret remains a valid target")

        for range in [NSRange(location: -1, length: 1),
                      NSRange(location: NSNotFound, length: 1),
                      NSRange(location: 1, length: Int.max),
                      NSRange(location: fixture.textView.textStorage.length + 1, length: 0)] {
            fixture.textView.setContentOffset(.zero, animated: false)
            fixture.textView.scrollReaderRangeToVisible(range)
            XCTAssertEqual(fixture.textView.contentOffset.y, 0, accuracy: 1)
        }
        XCTAssertTrue(fixture.textView.textLayoutManager === fixture.layout)
    }
}
