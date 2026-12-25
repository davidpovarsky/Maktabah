import SwiftUI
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

    /// The first drawing of a page opened for a verse already shows it, whether the page has its size (a relaunch, when
    /// the text comes late) or not (a search result), and a place of the page's own is left alone.
    func testAPageOpenedForAVerseIsFirstDrawnThere() throws {
        for hasSize in [true, false] {
            let (window, text, _) = try reader()
            defer { window.isHidden = true }
            let box = try XCTUnwrap(text.superview)
            if !hasSize {
                box.frame.size = .zero
                box.layoutIfNeeded()
            }
            text.pendingRestoreOffset = 0
            if hasSize { text.applyPendingScrollRestore() }
            text.openPage(at: range(of: 16))
            if !hasSize {
                box.frame.size = CGSize(width: 402, height: 874)
                box.layoutIfNeeded()
                text.layoutIfNeeded()
            }
            XCTAssertTrue(try isShown(range(of: 16), in: text), "has size \(hasSize)")

            text.pendingRestoreOffset = 700
            text.applyPendingScrollRestore()
            let own = text.contentOffset.y
            text.openPage(at: range(of: 1))
            XCTAssertEqual(text.contentOffset.y, own, accuracy: 1, "the saved place was lost")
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

    /// The steps of a turn as measured in the app on the iPhone: first the camera's sides at the old height, then the
    /// new size, and only after about 0.4 s the text's real height, with which UIKit goes to the paragraph's start.
    /// A test that looked before that passed while the phone was wrong (app 16).
    private func turnInTheAppsSteps(_ text: DraggedTextView, landscape: Bool) async throws {
        let box = try XCTUnwrap(text.superview)
        let sizes = landscape ? [CGSize(width: 278, height: 874), CGSize(width: 750, height: 402)]
            : [CGSize(width: 874, height: 402), CGSize(width: 402, height: 874)]
        // Only the first step is animated: with both or neither animated, UIKit did not lose the place (measured).
        UIView.animate(withDuration: 0.4) {
            text.contentInset = .init(top: landscape ? 78 : 116, left: 0, bottom: 82, right: 0)
            box.frame.size = sizes[0]
            box.layoutIfNeeded()
            text.layoutIfNeeded()
        }
        try await Task.sleep(for: .milliseconds(40))
        box.frame.size = sizes[1]
        box.layoutIfNeeded()
        text.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(1500))
    }

    func testAFoundWordOutlivesTheLateRealHeight() async throws {
        let paragraph = (0..<1400).map { "מילה\($0)" }.joined(separator: " ")
        let chapter = verses.joined(separator: "\n\n\n")
        for (string, word) in [(paragraph, "מילה1100"), (chapter, "(16)")] {
            let (window, text, _) = try reader(string)
            defer { window.isHidden = true }
            let found = (string as NSString).range(of: word)
            text.scrollReaderRangeToVisible(found)
            try await Task.sleep(for: .milliseconds(1200))
            for landscape in [true, false, true, false] {
                try await turnInTheAppsSteps(text, landscape: landscape)
                XCTAssertTrue(try isInSight(found, in: text), "\(word), landscape \(landscape), at \(text.contentOffset.y) of \(text.contentSize.height)")
            }
        }
    }

    func testTheLineBeingReadOutlivesTheLateRealHeight() async throws {
        let paragraph = (0..<1400).map { "מילה\($0)" }.joined(separator: " ")
        let (window, text, _) = try reader(paragraph)
        defer { window.isHidden = true }
        text.scrollReaderRangeToVisible((paragraph as NSString).range(of: "מילה1100"))
        try await Task.sleep(for: .milliseconds(1200))
        text.setContentOffset(CGPoint(x: 0, y: text.contentOffset.y - 900), animated: false)
        try await Task.sleep(for: .milliseconds(300))
        let read = try firstCharacterInSight(text)
        for landscape in [true, false, true, false] {
            try await turnInTheAppsSteps(text, landscape: landscape)
            XCTAssertEqual(try firstCharacterInSight(text), read, accuracy: 120, "landscape \(landscape)")
        }
    }

    // MARK: A real turn

    private func subviews<V: UIView>(_ type: V.Type, in view: UIView) -> [V] {
        ((view as? V).map { [$0] } ?? []) + view.subviews.flatMap { subviews(type, in: $0) }
    }

    private func turn(_ window: UIWindow, landscape: Bool) async throws {
        let scene = try XCTUnwrap(window.windowScene)
        window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: landscape ? .landscapeRight : .portrait))
        for _ in 0..<100 where (window.bounds.width > window.bounds.height) != landscape {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(window.bounds.width > window.bounds.height, landscape, "the device did not turn")
        // Longer than the turn and than everything that follows it.
        try await Task.sleep(for: .seconds(3))
    }

    /// The app's own reader page with its bars in a window of the device's size, which UIKit itself turns. The bars,
    /// the camera's side and the text's real height then arrive in UIKit's order: a view that a test resizes gets them
    /// at once, and passed while the phone showed another part of the paragraph (app 16).
    private func onTheRealPage(_ string: String, _ check: (UIWindow, iOSCustomIbarotTextView) async throws -> Void) async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "an iPad's window may refuse to turn")
        let manager = iOSNavigationManager()
        manager.temporaryLibrarySession = true
        defer { BackendCoordinator.shared.removeSwitchParticipant(manager) }
        let book = BooksData(id: 9_300, book: "Test", archive: 0, muallif: 1)
        book.backendLocator = TextLocator(backend: .sefaria, workKey: "Test", position: .canonicalRef("Test 1"))
        let model = ReaderViewModel(book: book)
        model.contentText = string
        let page = NavigationStack {
            Color.clear.navigationDestination(isPresented: .constant(true)) {
                iOSReaderWorkspaceView(book: book, viewModel: model)
            }
        }
        .environment(manager)
        .environment(\.layoutDirection, .rightToLeft)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: page)
        window.makeKeyAndVisible()
        try await turn(window, landscape: false)
        var failure: Error?
        do {
            let text = try XCTUnwrap(subviews(iOSCustomIbarotTextView.self, in: window).first)
            XCTAssertEqual(text.textStorage.length, (string as NSString).length, "the page does not show the test's text")
            try await check(window, text)
        } catch { failure = error }
        try await turn(window, landscape: false)
        window.isHidden = true
        if let failure { throw failure }
    }

    private func isInSight(_ range: NSRange, in text: UITextView) throws -> Bool {
        let start = try XCTUnwrap(text.position(from: text.beginningOfDocument, offset: range.location))
        let line = text.convert(text.caretRect(for: start), from: text.textInputView)
        return line.minY >= text.contentOffset.y + text.adjustedContentInset.top - 2
            && line.maxY <= text.contentOffset.y + text.bounds.height - text.adjustedContentInset.bottom + 2
    }

    private func firstCharacterInSight(_ text: UITextView) throws -> Int {
        let point = CGPoint(x: text.bounds.midX, y: text.contentOffset.y + text.adjustedContentInset.top + 4)
        let place = try XCTUnwrap(text.closestPosition(to: text.textInputView.convert(point, from: text)))
        return text.offset(from: text.beginningOfDocument, to: place)
    }

    /// Or Sameach on Talmud Torah 1:2 is one paragraph of about this length.
    private var veryLongParagraph: String {
        (0..<2500).map { "מילה\($0)" }.joined(separator: " ")
    }

    func testFoundWordsInAVeryLongParagraphStayOnARealTurn() async throws {
        let found = (veryLongParagraph as NSString).range(of: "מילה1700")
        try await onTheRealPage(veryLongParagraph) { window, text in
            text.scrollReaderRangeToVisible(found)
            try await Task.sleep(for: .milliseconds(500))
            XCTAssertTrue(try self.isInSight(found, in: text), "before turning")
            for landscape in [true, false, true, false] {
                try await self.turn(window, landscape: landscape)
                XCTAssertTrue(try self.isInSight(found, in: text), "landscape \(landscape), \(text.contentOffset.y) of \(text.contentSize.height)")
            }
        }
    }

    func testFoundWordsInAMishnahStayOnARealTurn() async throws {
        let chapter = verses.joined(separator: "\n\n\n")
        let found = (chapter as NSString).range(of: "(16)")
        try await onTheRealPage(chapter) { window, text in
            text.scrollReaderRangeToVisible(found)
            try await Task.sleep(for: .milliseconds(500))
            for landscape in [true, false, true, false] {
                try await self.turn(window, landscape: landscape)
                XCTAssertTrue(try self.isInSight(found, in: text), "landscape \(landscape), \(text.contentOffset.y) of \(text.contentSize.height)")
            }
        }
    }

    func testTheLineBeingReadStaysOnARealTurn() async throws {
        let found = (veryLongParagraph as NSString).range(of: "מילה1700")
        try await onTheRealPage(veryLongParagraph) { window, text in
            text.scrollReaderRangeToVisible(found)
            try await Task.sleep(for: .milliseconds(500))
            text.setContentOffset(CGPoint(x: text.contentOffset.x, y: text.contentOffset.y + 900), animated: false)
            try await Task.sleep(for: .milliseconds(1500))
            let read = NSRange(location: try self.firstCharacterInSight(text), length: 1)
            for landscape in [true, false, true, false] {
                try await self.turn(window, landscape: landscape)
                XCTAssertEqual(try self.firstCharacterInSight(text), read.location, accuracy: 120, "landscape \(landscape)")
            }
        }
    }

    // MARK: What is drawn, over many turns

    /// The marked words' pixels between the bars. TextKit's own answer is no proof: when it had the text above only
    /// estimated it put the found words "in sight" while the page showed other mishnayot (app 17).
    private func drawnMark(_ text: UITextView, in window: UIWindow) throws -> Int {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let picture = try XCTUnwrap(image.cgImage), side = picture.width
        var pixels = [UInt8](repeating: 0, count: side * picture.height * 4)
        try XCTUnwrap(CGContext(data: &pixels, width: side, height: picture.height, bitsPerComponent: 8, bytesPerRow: side * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            .draw(picture, in: CGRect(x: 0, y: 0, width: side, height: picture.height))
        let free = text.convert(text.bounds.inset(by: text.adjustedContentInset), to: window).intersection(window.bounds)
        return (Int(free.minY)..<Int(free.maxY)).reduce(0) { sum, y in
            sum + (Int(free.minX)..<Int(free.maxX)).filter { x in
                let i = (y * side + x) * 4
                return pixels[i] > 200 && pixels[i + 1] < 90 && pixels[i + 2] < 90
            }.count
        }
    }

    /// Where the word lies when all the text above it has its real height: measured in a layout of its own, because
    /// asking the page itself would lay it out and hide the fault.
    private func realPlace(of range: NSRange, in text: UITextView) throws -> CGFloat {
        let content = NSTextContentStorage(), manager = NSTextLayoutManager()
        content.addTextLayoutManager(manager)
        let container = NSTextContainer(size: CGSize(width: text.textContainer.size.width, height: 0))
        container.lineFragmentPadding = text.textContainer.lineFragmentPadding
        manager.textContainer = container
        content.textStorage?.setAttributedString(text.textStorage)
        manager.ensureLayout(for: manager.documentRange)
        let start = try XCTUnwrap(content.location(manager.documentRange.location, offsetBy: range.location))
        let fragment = try XCTUnwrap(manager.textLayoutFragment(for: start))
        let inside = content.offset(from: fragment.rangeInElement.location, to: start)
        let line = try XCTUnwrap(fragment.textLineFragments.first { NSLocationInRange(inside, $0.characterRange) })
        return text.textContainerInset.top + fragment.layoutFragmentFrame.minY + line.typographicBounds.minY
    }

    private func place(of range: NSRange, in text: UITextView) throws -> CGFloat {
        text.caretRect(for: try XCTUnwrap(text.position(from: text.beginningOfDocument, offset: range.location))).minY
    }

    func testFoundWordsAreDrawnAfterEveryOfSixTurns() async throws {
        let string = AvotChapter.text
        let found = (string as NSString).range(of: "לא עליך המלאכה לגמור")
        try await onTheRealPage(string) { window, text in
            text.scrollReaderRangeToVisible(found)
            text.textStorage.addAttribute(.backgroundColor, value: UIColor.red, range: found)
            try await Task.sleep(for: .milliseconds(1200))
            let before = try self.drawnMark(text, in: window)
            XCTAssertGreaterThan(before, 300, "the mark is not drawn before turning")
            for turn in 1...6 {
                for landscape in [true, false] {
                    try await self.turn(window, landscape: landscape)
                    let drawn = try self.drawnMark(text, in: window)
                    XCTAssertGreaterThan(drawn, before / 2, "turn \(turn), landscape \(landscape), \(text.contentOffset.y) of \(text.contentSize.height)")
                    // On an estimate the words can still land in sight, and are lost a turn later.
                    XCTAssertEqual(try self.place(of: found, in: text), try self.realPlace(of: found, in: text), accuracy: 30,
                                   "turn \(turn), landscape \(landscape): an estimated place")
                }
            }
        }
    }

    /// The same without the device's own turn, for the iPad too.
    func testFoundWordsAreDrawnAfterManyChangesOfWidth() async throws {
        let string = AvotChapter.text
        let found = (string as NSString).range(of: "לא עליך המלאכה לגמור")
        let (window, text, _) = try reader(string)
        defer { window.isHidden = true }
        text.textStorage.addAttribute(.backgroundColor, value: UIColor.red, range: found)
        text.scrollReaderRangeToVisible(found)
        try await Task.sleep(for: .milliseconds(1200))
        let before = try drawnMark(text, in: window)
        XCTAssertGreaterThan(before, 300, "the mark is not drawn before turning")
        for turn in 1...6 {
            // In landscape a window that did not turn cuts the text's sides, so only the way back is read.
            try await turnInTheAppsSteps(text, landscape: true)
            try await turnInTheAppsSteps(text, landscape: false)
            let drawn = try drawnMark(text, in: window)
            XCTAssertGreaterThan(drawn, before / 2, "turn \(turn), \(text.contentOffset.y) of \(text.contentSize.height)")
            XCTAssertEqual(try place(of: found, in: text), try realPlace(of: found, in: text), accuracy: 30, "turn \(turn): an estimated place")
        }
    }

    @MainActor private final class Standstill {
        private(set) var count = 0
        func happen() {
            count += 1
            usleep(1_500_000)
        }
    }

    /// On a busy device the app can stand still after a turn. UIKit's late correction then comes more than a second
    /// after the turn and could be taken for someone's scrolling (app 18 on a loaded Mac lost the words in landscape).
    func testFoundWordsOutliveAStandstillAfterATurn() async throws {
        let string = AvotChapter.text
        let found = (string as NSString).range(of: "לא עליך המלאכה לגמור")
        try await onTheRealPage(string) { window, text in
            text.scrollReaderRangeToVisible(found)
            text.textStorage.addAttribute(.backgroundColor, value: UIColor.red, range: found)
            try await Task.sleep(for: .milliseconds(1200))
            let before = try self.drawnMark(text, in: window)
            XCTAssertGreaterThan(before, 300, "the mark is not drawn before turning")
            let standstill = Standstill()
            let watch = text.observe(\.bounds, options: [.old, .new]) { _, change in
                guard let old = change.oldValue?.width, let new = change.newValue?.width, abs(new - old) > 200 else { return }
                Task { @MainActor in standstill.happen() }
            }
            defer { watch.invalidate() }
            for turn in 1...6 {
                try await self.turn(window, landscape: !turn.isMultiple(of: 2))
                XCTAssertGreaterThan(try self.drawnMark(text, in: window), before / 2,
                                     "turn \(turn), \(text.contentOffset.y) of \(text.contentSize.height)")
            }
            XCTAssertGreaterThanOrEqual(standstill.count, 6, "the app never stood still")
        }
    }

    /// A tap on the page hides its bars. The kept words must not move with the bar's edge.
    func testTheTextStandsStillWhenOnlyTheBarsChange() throws {
        let (window, text, _) = try reader(longParagraph)
        defer { window.isHidden = true }
        text.scrollReaderRangeToVisible((longParagraph as NSString).range(of: "מילה600"))
        text.layoutIfNeeded()
        let before = text.contentOffset.y
        for insets in [UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0), UIEdgeInsets(top: 118, left: 0, bottom: 84, right: 0)] {
            text.contentInset = insets
            text.layoutIfNeeded()
            XCTAssertEqual(text.contentOffset.y, before, accuracy: 1)
        }
    }
}
