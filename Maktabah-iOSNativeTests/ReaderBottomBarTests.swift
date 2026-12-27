import HanlinChatPresentation
import SwiftUI
import UIKit
import XCTest
@testable import Maayanot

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

    /// iPad in portrait with the contents open: a longer place pushed the contents button off the left edge (app 14).
    func testALongPlaceLeavesTheIPadsButtonsOnTheScreen() async throws {
        XCTAssertLessThanOrEqual(iOSReaderBottomToolbarView.labelWidth(reader: 514, isPhone: false, largeText: false), 104)
        XCTAssertEqual(iOSReaderBottomToolbarView.labelWidth(reader: 402, isPhone: true, largeText: false), 102)
        XCTAssertEqual(iOSReaderBottomToolbarView.labelWidth(reader: 0, isPhone: false, largeText: true), 55)
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPhone has its own test")
        for place in ["פניני הלכה, תפילה ט״ו:י״א", "Mishneh Torah, Foundations of the Torah 3"] {
            let window = try bar(place, width: 514, size: (.large, .large), rightToLeft: true)
            defer { window.isHidden = true }
            func items(_ view: UIView) -> [UIView] {
                view.isHidden ? [] : (String(describing: type(of: view)).contains("BarItemHost") ? [view] : view.subviews.flatMap(items))
            }
            for _ in 0..<20 where items(window).isEmpty { try await Task.sleep(for: .milliseconds(100)) }
            try await Task.sleep(for: .milliseconds(200))
            XCTAssertEqual(items(window).count, 6, "place, back, forward, notes, assistant, contents: \(place)")
            for item in items(window) {
                let frame = item.convert(item.bounds, to: window)
                XCTAssertTrue(window.bounds.contains(frame), "off the screen at \(frame): \(place)")
            }
        }
    }

    /// A book opened from a search result had a fifth button in the top bar, and the system dropped the name.
    func testTheBooksNameStaysBesideTheSearchMarks() async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the iPad's bar has room for the button")
        for name in ["שמות", "פניני הלכה, תפילה"] {
            let manager = iOSNavigationManager()
            manager.temporaryLibrarySession = true
            defer { BackendCoordinator.shared.removeSwitchParticipant(manager) }
            let book = BooksData(id: 9_201, book: name, archive: 0, muallif: 1)
            book.backendLocator = TextLocator(backend: .sefaria, workKey: "Test", position: .canonicalRef("Test 1"))
            let model = ReaderViewModel(book: book)
            model.searchText = "תפילין"
            model.highlightTerms = ["תפילין"]
            XCTAssertTrue(model.hasActiveSearchHighlight)
            let root = NavigationStack {
                Color.clear.navigationDestination(isPresented: .constant(true)) {
                    iOSReaderWorkspaceView(book: book, viewModel: model)
                }
            }
            .environment(manager)
            .environment(\.layoutDirection, .rightToLeft)
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            window.rootViewController = UIHostingController(rootView: root)
            window.makeKeyAndVisible()
            defer { window.isHidden = true }
            func bar(_ controller: UIViewController?) -> UINavigationController? {
                (controller as? UINavigationController) ?? controller?.children.lazy.compactMap(bar).first
            }
            var item: UINavigationItem?
            for _ in 0..<50 where item?.titleView?.window == nil {
                try await Task.sleep(for: .milliseconds(100))
                item = bar(window.rootViewController)?.topViewController?.navigationItem
            }
            let title = try XCTUnwrap(item?.titleView, "no name for \(name)")
            XCTAssertNotNil(title.window, "the name is not in the bar: \(name)")
            XCTAssertGreaterThan(title.bounds.width, 30, "no room for the name: \(name)")
            XCTAssertEqual(item?.trailingItemGroups.flatMap(\.barButtonItems).count, 3, "study panel, open books, more")
            // With the search button in the bar 57 pt were left here, and even "בראשית" was cut.
            if name.count > 10, window.bounds.width >= 390 {
                XCTAssertGreaterThan(title.bounds.width, 80, "the long name has less room than the bar leaves it")
            }
        }
    }

    /// The iPhone's bar and slider said "ברכות, ב., א" for a page with no paragraph chosen (bug check of 2a1bdb842).
    func testTheBarNamesAParagraphOnlyWhenOneWasChosen() {
        func label(unit: String?, chosen: String? = nil, fallback: String? = "ברכות, ב., א", work: Bool) -> String {
            ReaderNavigationDisplayPolicy.label(workTitle: "ברכות", navigationUnitTitle: unit,
                explicitSelectionRef: chosen, emptyFallback: fallback, showsWorkTitle: work)
        }
        XCTAssertEqual(label(unit: "דף ב.", work: true), "ברכות, דף ב.")
        XCTAssertEqual(label(unit: "דף ב.", work: false), "דף ב.")
        XCTAssertEqual(label(unit: "דף ב:", chosen: "ברכות, ב:, ב", work: true), "ברכות, ב:, ב")
        XCTAssertEqual(label(unit: "דף ב:", chosen: "ברכות, ב:, ב", work: false), "ב:, ב")
        XCTAssertEqual(label(unit: nil, work: true), "ברכות, ב., א", "contents without units: the place stays")
        XCTAssertEqual(label(unit: nil, fallback: nil, work: true), "ברכות", "still looking: no paragraph meanwhile")
    }
}
