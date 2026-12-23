import HanlinChatPresentation
import SwiftUI
import UIKit
import XCTest
@testable import Maktabah

/// The iPhone reader's bottom bar keeps every original button in sight: place, back, forward, notes, contents.
/// One button more, or a place label at full width, folded the contents button into the system's "…", which
/// opened nothing on iOS 27.2 (app 7). The contents were then out of reach in portrait.
@MainActor
final class ReaderBottomBarTests: XCTestCase {
    private func bar(_ place: String, width: CGFloat, size: (DynamicTypeSize, UIContentSizeCategory), rightToLeft: Bool) throws -> UIWindow {
        let book = BooksData(id: 9_200, book: place, archive: 0, muallif: 1)
        // With a locator and no loaded section the bar shows the book's name: a label of any length.
        book.backendLocator = TextLocator(backend: .sefaria, workKey: "Test", position: .canonicalRef("Test 1"))
        let model = ReaderViewModel(book: book)
        XCTAssertEqual(model.statusSubtitle, place)
        let root = NavigationStack {
            Color.clear.toolbar {
                ToolbarItemGroup(placement: .bottomBar) {
                    iOSReaderBottomToolbarView(viewModel: model, onShowTableOfContents: {}, readerWidth: width,
                                               showingAnnotationsList: .constant(false))
                }
            }
        }
        .environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
        .environment(\.maayanotHanlinLaunch, MaayanotHanlinLaunchAction(title: "Ask", controller: .init()))
        .dynamicTypeSize(size.0)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: width > 600 ? 375 : 700)
        window.traitOverrides.preferredContentSizeCategory = size.1
        window.rootViewController = UIHostingController(rootView: root)
        window.makeKeyAndVisible()
        return window
    }

    /// The system hosts each SwiftUI bar item in a "BarItemHost" and draws its own "…" as a "ButtonBarButton".
    private func count(_ name: String, in view: UIView) -> Int {
        if view.isHidden { return 0 }
        return (String(describing: type(of: view)).contains(name) ? 1 : 0)
            + view.subviews.reduce(0) { $0 + count(name, in: $1) }
    }

    func testNothingFoldsAwayOnTheIPhone() async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the iPad's bar is wider and holds more")
        let places = ["שמות כ׳", "ברכות דף קכ״ב ע״ב", "Song of Songs 3", "Mishneh Torah, Foundations of the Torah 3"]
        let sizes: [(DynamicTypeSize, UIContentSizeCategory)] = [(.large, .large), (.xLarge, .extraLarge),
            (.xxxLarge, .extraExtraExtraLarge), (.accessibility5, .accessibilityExtraExtraExtraLarge)]
        for place in places {
            for width in [375, 402, 667] as [CGFloat] {
                for size in sizes {
                    for rightToLeft in [true, false] {
                        let window = try bar(place, width: width, size: size, rightToLeft: rightToLeft)
                        defer { window.isHidden = true }
                        for _ in 0..<20 where count("BarItemHost", in: window) == 0 {
                            try await Task.sleep(for: .milliseconds(100))
                        }
                        try await Task.sleep(for: .milliseconds(200))
                        let label = "\(place), \(Int(width)) pt, text size \(size.0), right to left \(rightToLeft)"
                        XCTAssertEqual(count("BarItemHost", in: window), 5, "a button is missing: \(label)")
                        XCTAssertEqual(count("_UIButtonBarButton", in: window), 0, "folded into the system's menu: \(label)")
                    }
                }
            }
        }
    }
}
