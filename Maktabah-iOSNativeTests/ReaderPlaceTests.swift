import UIKit
import XCTest
@testable import Maktabah

/// Turned to landscape, the reader went from Avot 2:16 to about 2:11 (app 14): after a change of width TextKit
/// has only estimated heights for the text above, and the old place was measured once, on the estimate.
@MainActor
final class ReaderPlaceTests: XCTestCase {
    private let verses = [16, 22, 12, 30, 9, 14, 12, 30, 28, 70, 12, 20, 36, 26, 17, 36].enumerated().map {
        "(\($0.offset + 1)) " + Array(repeating: "מלאכה", count: $0.element).joined(separator: " ")
    }

    /// A finger cannot be faked, so a test says when it scrolls.
    private final class DraggedTextView: iOSCustomIbarotTextView {
        var isScrolledByFinger = false
        override var isDragging: Bool { isScrolledByFinger || super.isDragging }
    }

    private func reader(_ string: String? = nil) throws -> (UIWindow, DraggedTextView, (Bool) -> Void) {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIViewController()
        window.isHidden = false
        let box = UIView(), text = DraggedTextView()
        text.contentInsetAdjustmentBehavior = .never
        text.translatesAutoresizingMaskIntoConstraints = false
        window.rootViewController?.view.addSubview(box)
        box.addSubview(text)
        // Constraints, as in the app: they set the bounds, which is where the place is taken. A frame does not.
        NSLayoutConstraint.activate([
            text.topAnchor.constraint(equalTo: box.topAnchor), text.bottomAnchor.constraint(equalTo: box.bottomAnchor),
            text.leadingAnchor.constraint(equalTo: box.leadingAnchor), text.trailingAnchor.constraint(equalTo: box.trailingAnchor),
        ])
        let turn = { (landscape: Bool) in
            text.contentInset = landscape ? .init(top: 62, left: 0, bottom: 60, right: 0) : .init(top: 118, left: 0, bottom: 84, right: 0)
            box.frame = landscape ? .init(x: 0, y: 0, width: 750, height: 402) : .init(x: 0, y: 0, width: 402, height: 874)
            box.layoutIfNeeded()
            text.layoutIfNeeded()
        }
        turn(false)
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = .rightToLeft
        style.alignment = .right
        style.lineSpacing = 6
        text.attributedText = NSAttributedString(string: string ?? verses.joined(separator: "\n\n\n"),
                                                 attributes: [.font: UIFont.systemFont(ofSize: 24), .paragraphStyle: style])
        text.layoutIfNeeded()
        return (window, text, turn)
    }

    private func range(of verse: Int) -> NSRange {
        (verses.joined(separator: "\n\n\n") as NSString).range(of: "(\(verse))")
    }

    private func isShown(_ range: NSRange, in text: UITextView) throws -> Bool {
        let start = try XCTUnwrap(text.position(from: text.beginningOfDocument, offset: range.location))
        let caret = text.caretRect(for: start)
        return caret.minY >= text.contentOffset.y + text.contentInset.top - 2
            && caret.maxY <= text.contentOffset.y + text.bounds.height - text.contentInset.bottom + 2
    }

    func testTheVerseTheReaderCameToStaysOnTheScreen() throws {
        for verse in [6, 13, 16] {
            let (window, text, turn) = try reader()
            defer { window.isHidden = true }
            text.scrollReaderRangeToVisible(range(of: verse))
            text.layoutIfNeeded()
            XCTAssertTrue(try isShown(range(of: verse), in: text), "verse \(verse) before turning")
            for landscape in [true, false, true] {
                turn(landscape)
                XCTAssertTrue(try isShown(range(of: verse), in: text), "verse \(verse), landscape \(landscape)")
            }
        }
    }

    /// The found word of a search result can be brought into view between a change of width and its layout.
    func testAPlaceKeptFromBeforeDoesNotOverrideAFoundWord() throws {
        let (window, text, _) = try reader()
        defer { window.isHidden = true }
        text.scrollReaderRangeToVisible(range(of: 4))
        text.layoutIfNeeded()
        text.bounds.size.width = 750
        text.scrollReaderRangeToVisible(range(of: 13))
        text.layoutIfNeeded()
        XCTAssertTrue(try isShown(range(of: 13), in: text))
    }

    func testAPlaceReachedByScrollingStays() throws {
        for verse in [10, 14] {
            let (window, text, turn) = try reader()
            defer { window.isHidden = true }
            text.scrollReaderRangeToVisible(range(of: verse))
            text.setContentOffset(CGPoint(x: 0, y: text.contentOffset.y + 300), animated: false)
            text.layoutIfNeeded()
            func top() throws -> Int {
                let point = CGPoint(x: text.bounds.midX, y: text.contentOffset.y + text.contentInset.top + 4)
                return text.offset(from: text.beginningOfDocument, to: try XCTUnwrap(text.closestPosition(to: point)))
            }
            let before = try top()
            turn(true)
            // Two landscape lines at most; the fault was several verses, 250 to 1,100 letters.
            XCTAssertEqual(try top(), before, accuracy: 160, "verse \(verse) in landscape")
            turn(false)
            XCTAssertEqual(try top(), before, accuracy: 160, "verse \(verse) back in portrait")
        }
    }

    /// One turn of the device reaches the text in steps: the height and the bars can change before the width, and
    /// the width changes again for the camera's side. The found word is outside the screen in some of them (app 15).
    func testAFoundWordSurvivesTheStepsOfATurn() throws {
        for verse in [13, 16] {
            let (window, text, turn) = try reader()
            defer { window.isHidden = true }
            text.scrollReaderRangeToVisible(range(of: verse))
            text.layoutIfNeeded()
            let box = try XCTUnwrap(text.superview)
            for size in [CGSize(width: 402, height: 402), CGSize(width: 874, height: 402)] {
                box.frame.size = size
                box.layoutIfNeeded()
                text.layoutIfNeeded()
            }
            turn(true)
            XCTAssertTrue(try isShown(range(of: verse), in: text), "verse \(verse) in landscape")
            // UIKit cuts the scroll position while the text's height is only estimated.
            text.contentOffset.y = -text.contentInset.top
            text.layoutIfNeeded()
            XCTAssertTrue(try isShown(range(of: verse), in: text), "verse \(verse) after a cut")
            turn(false)
            XCTAssertTrue(try isShown(range(of: verse), in: text), "verse \(verse) back in portrait")
        }
    }

    private var longParagraph: String {
        (0..<900).map { "מילה\($0)" }.joined(separator: " ")
    }

    func testAFoundWordDeepInALongParagraphStays() throws {
        let (window, text, turn) = try reader(longParagraph)
        defer { window.isHidden = true }
        let found = (longParagraph as NSString).range(of: "מילה600")
        text.scrollReaderRangeToVisible(found)
        text.layoutIfNeeded()
        for landscape in [true, false, true, false] {
            turn(landscape)
            XCTAssertTrue(try isShown(found, in: text), "landscape \(landscape)")
        }
    }

    func testAfterScrollingThePlaceBeingReadIsKeptAndNotTheFoundWord() throws {
        let (window, text, turn) = try reader(longParagraph)
        defer { window.isHidden = true }
        text.scrollReaderRangeToVisible((longParagraph as NSString).range(of: "מילה600"))
        text.layoutIfNeeded()
        text.isScrolledByFinger = true
        text.contentOffset.y -= 1200
        text.setNeedsLayout()
        text.layoutIfNeeded()
        text.isScrolledByFinger = false
        func top() throws -> Int {
            let point = CGPoint(x: text.bounds.midX, y: text.contentOffset.y + text.contentInset.top + 4)
            return text.offset(from: text.beginningOfDocument, to: try XCTUnwrap(text.closestPosition(to: point)))
        }
        let before = try top()
        for landscape in [true, false] {
            turn(landscape)
            XCTAssertEqual(try top(), before, accuracy: 160, "landscape \(landscape)")
        }
    }
}
