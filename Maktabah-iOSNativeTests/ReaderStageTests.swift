import SwiftUI
import UIKit
import XCTest
@testable import Maktabah

/// The iPad reader is a split view and must never stand inside a screen's NavigationStack: there SwiftUI could lay
/// it out thousands of times on a busy device. The loop itself comes and goes, so this checks the structure of the
/// real layout. See docs/FORK_DECISIONS.md, "The iPad reader is never pushed".
@MainActor
final class ReaderStageTests: XCTestCase {
    private struct Layout: View {
        let manager: iOSNavigationManager
        @State var tab: iOSTab
        @State private var columns: NavigationSplitViewVisibility = .detailOnly
        @State private var settings = false
        @State private var publications = MaktabahNativeRootPublicationSource()
        @State private var sidebar = ReaderSidebarPageCoordinator()

        var body: some View {
            iPadLayout(bManager: manager,
                       selectedTab: .init($tab, source: publications, recorded: \.recordsSelection),
                       columnVisibility: .init($columns, source: publications, recorded: \.recordsColumnVisibility),
                       showSettings: .init($settings, source: publications, recorded: \.recordsSettings),
                       sidebar: sidebar, libraryOnly: true)
                .environment(manager)
        }
    }

    func testABookFromTheLibraryIsNotInsideAStack() async throws { try await openAndClose(from: .viewer) }
    func testABookFromTheSearchResultsIsNotInsideAStack() async throws { try await openAndClose(from: .search) }

    // MARK: The iPhone's two bottom bars

    /// The app as launched: the saved tab is on screen first, and the session then brings the book and its own tab.
    private struct Phone: View {
        let manager: iOSNavigationManager
        let session: iOSReaderSession?
        @State var tab: iOSTab
        @State private var settings = false
        @State private var publications = MaktabahNativeRootPublicationSource()

        var body: some View {
            iPhoneLayout(bManager: manager,
                         selectedTab: .init($tab, source: publications, recorded: \.recordsSelection),
                         showSettings: .init($settings, source: publications, recorded: \.recordsSettings))
                .environment(manager)
                .onAppear { if let session { manager.restoreSessionFromData(session) } }
        }
    }

    /// The tab bar lay over the reader's own bar, so the contents could not be reached.
    func testARestoredBookHidesTheTabBarWhicheverTabWasLast() async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the iPad's reader covers the tabs")
        let saved = UserDefaults.standard.object(forKey: "lastSelectedTab")
        defer { UserDefaults.standard.set(saved, forKey: "lastSelectedTab") }
        for last in [iOSTab.viewer, .annotations, .history] {
            UserDefaults.standard.set(last.rawValue, forKey: "lastSelectedTab")
            let manager = iOSNavigationManager()
            manager.switchToMode(last.appMode)
            let place = TextLocator(backend: .sefariaEmbedded, workKey: "Exodus", position: .canonicalRef("Exodus 1"))
            let id = UUID()
            let session = iOSReaderSession(activeTabId: id, selectedTabModeRaw: AppMode.viewer.rawValue, tabs: [
                iOSReaderTabSession(id: id, bookId: -21, bookTitle: "Exodus", backendLocator: place, locator: place),
            ])
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            window.rootViewController = UIHostingController(rootView: Phone(manager: manager, session: session, tab: last))
            window.makeKeyAndVisible()
            defer { window.isHidden = true }
            try await wait("the reader after \(last)") {
                self.controllers(UINavigationController.self, in: window).contains { $0.viewControllers.count == 2 }
            }
            try await Task.sleep(for: .seconds(2))
            let tabs = try XCTUnwrap(controllers(UITabBarController.self, in: window).first)
            XCTAssertTrue(tabs.isTabBarHidden, "the tab bar lies over the reader's bar after \(last)")
            manager.selectedBook = nil
            try await wait("the tab bar in the library after \(last)") { !tabs.isTabBarHidden }
        }
    }

    func testTheFirstBookOpenedFromTheNotesTabHidesTheTabBar() async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the iPad's reader covers the tabs")
        let saved = UserDefaults.standard.object(forKey: "lastSelectedTab")
        defer { UserDefaults.standard.set(saved, forKey: "lastSelectedTab") }
        UserDefaults.standard.set(iOSTab.annotations.rawValue, forKey: "lastSelectedTab")
        let manager = iOSNavigationManager()
        manager.switchToMode(.annotations)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Phone(manager: manager, session: nil, tab: .annotations))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await wait("the tabs") { self.controllers(UITabBarController.self, in: window).count == 1 }
        try await Task.sleep(for: .seconds(1))
        let tabs = try XCTUnwrap(controllers(UITabBarController.self, in: window).first)
        XCTAssertFalse(tabs.isTabBarHidden, "no book yet")
        open("Exodus", id: -21, from: .viewer, with: manager)
        try await wait("the reader") {
            self.controllers(UINavigationController.self, in: window).contains { $0.viewControllers.count == 2 }
        }
        try await Task.sleep(for: .seconds(2))
        XCTAssertTrue(tabs.isTabBarHidden, "the tab bar lies over the reader's bar")
    }

    /// The tabs' own request for the reader must not undo the search screen's, which frees the room for the keyboard.
    func testTheSearchTabHidesTheTabBarWhileTheKeyboardIsUp() async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the iPad keeps its tabs")
        let saved = UserDefaults.standard.object(forKey: "lastSelectedTab")
        defer { UserDefaults.standard.set(saved, forKey: "lastSelectedTab") }
        UserDefaults.standard.set(iOSTab.search.rawValue, forKey: "lastSelectedTab")
        let manager = iOSNavigationManager()
        manager.switchToMode(iOSTab.search.appMode)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Phone(manager: manager, session: nil, tab: .search))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await wait("the tabs") { self.controllers(UITabBarController.self, in: window).count == 1 }
        try await Task.sleep(for: .seconds(1))
        let tabs = try XCTUnwrap(controllers(UITabBarController.self, in: window).first)
        XCTAssertFalse(tabs.isTabBarHidden, "no keyboard yet")
        NotificationCenter.default.post(name: UIResponder.keyboardWillShowNotification, object: nil)
        try await wait("the tab bar to leave for the keyboard") { tabs.isTabBarHidden }
        NotificationCenter.default.post(name: UIResponder.keyboardWillHideNotification, object: nil)
        try await wait("the tab bar after the keyboard") { !tabs.isTabBarHidden }
    }

    private func openAndClose(from host: AppMode) async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPhone's reader is not a split view")
        let manager = iOSNavigationManager()
        manager.temporaryLibrarySession = true
        manager.switchToMode(host)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Layout(manager: manager, tab: iOSTab(appMode: host)))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await wait("the tabs") { self.controllers(UITabBarController.self, in: window).count == 1 }
        XCTAssertTrue(controllers(UISplitViewController.self, in: window).isEmpty, "a reader before any book is open")

        manager.openBook(BooksData(id: -21, title: "Exodus", backendLocator: TextLocator(
            backend: .sefariaEmbedded, workKey: "Exodus", position: .canonicalRef("Exodus 1"))),
            options: OpenBookOptions(recordHistory: false, presentingMode: host))
        try await wait("the reader") { !self.controllers(UISplitViewController.self, in: window).isEmpty }
        let splits = controllers(UISplitViewController.self, in: window)
        XCTAssertEqual(splits.count, 1)
        for split in splits {
            XCTAssertNil(split.navigationController, "the reader was pushed into a stack")
            XCTAssertNil(split.tabBarController, "the reader stands above the tabs, not in one of them")
        }

        manager.openTabs.map(\.id).forEach { manager.closeTab(id: $0) }
        try await wait("the reader to leave") { self.controllers(UISplitViewController.self, in: window).isEmpty }
        XCTAssertEqual(controllers(UITabBarController.self, in: window).count, 1, "the screens stayed below the book")
    }

    // MARK: Leaving by a pinch: only a book its search result opened

    func testOnlyABookFromAResultLeavesByAPinch() async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPhone's reader is not on this stage")
        let manager = iOSNavigationManager()
        manager.temporaryLibrarySession = true
        manager.switchToMode(.search)
        let window = try show(manager, tab: .search)
        defer { window.isHidden = true }
        try await wait("the tabs") { self.controllers(UITabBarController.self, in: window).count == 1 }
        XCTAssertFalse(pinchLeaves(in: window), "there is no book yet")

        open("Exodus", id: -21, from: .search, with: manager)
        try await wait("the pinch over a result's book") { self.pinchLeaves(in: window) }
        let result = try XCTUnwrap(manager.activeTabId)
        let pinch = try XCTUnwrap(window.gestureRecognizers?.first { $0.name == MaayanotReaderPinch.gestureName })
        let touch = Touch()
        touch.touched = try XCTUnwrap(window.hitTest(CGPoint(x: window.bounds.midX, y: window.bounds.midY), with: nil))
        XCTAssertEqual(pinch.delegate?.gestureRecognizer?(pinch, shouldReceive: touch), true, "fingers on the page")
        touch.touched = UIView()
        XCTAssertEqual(pinch.delegate?.gestureRecognizer?(pinch, shouldReceive: touch), false, "fingers on a sheet above the book")

        // The same screen, but a tab the search did not open.
        open("Leviticus", id: -22, from: .viewer, with: manager)
        try await wait("the pinch to end with another tab") { !self.pinchLeaves(in: window) }
        manager.selectTab(id: result)
        try await wait("the pinch over the result's tab again") { self.pinchLeaves(in: window) }
        XCTAssertEqual(manager.openTabs.count, 2)
    }

    func testABookFromTheLibraryOrHistoryDoesNotLeaveByAPinch() async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPhone's reader is not on this stage")
        for screen in [AppMode.viewer, .history] {
            let manager = iOSNavigationManager()
            manager.temporaryLibrarySession = true
            manager.switchToMode(screen)
            let window = try show(manager, tab: iOSTab(appMode: screen))
            defer { window.isHidden = true }
            try await wait("the tabs") { self.controllers(UITabBarController.self, in: window).count == 1 }
            open("Exodus", id: -21, from: .viewer, with: manager)
            XCTAssertEqual(manager.readerOpenedOver, screen, "the screen to keep below the opening book")
            try await wait("the reader") { !self.controllers(UISplitViewController.self, in: window).isEmpty }
            try await Task.sleep(for: .seconds(1))
            XCTAssertFalse(pinchLeaves(in: window), "a book for study closed by accident, from \(screen)")
        }
    }

    func testAPinchLeavesOnlyWhenThePageIsSmallOrOnItsWay() {
        XCTAssertTrue(MaayanotReaderPinch.leaves(scale: 0.5, velocity: 0))
        XCTAssertTrue(MaayanotReaderPinch.leaves(scale: 0.8, velocity: -1), "a quick pinch")
        XCTAssertFalse(MaayanotReaderPinch.leaves(scale: 0.9, velocity: -0.2), "a small pinch")
        XCTAssertFalse(MaayanotReaderPinch.leaves(scale: 0.5, velocity: 1), "the fingers were spreading again")
        XCTAssertFalse(MaayanotReaderPinch.leaves(scale: 0.95, velocity: .nan))
        XCTAssertEqual(MaayanotReaderPinch.pageScale(1.4), 1, "never larger than the screen")
    }

    func testAPinchedPageEndsExactlyOnItsCard() {
        let page = CGRect(x: 0, y: 0, width: 820, height: 1180), card = CGRect(x: 40, y: 700, width: 740, height: 120)
        let held = MaayanotReaderPinch(scale: 0.6, start: CGPoint(x: 300, y: 500), now: CGPoint(x: 380, y: 620))
        let rest = held.landing(on: card, page: page), center = held.center(of: page)
        XCTAssertEqual(page.height * held.scale * rest.scale, card.height, accuracy: 0.01, "inside the card")
        XCTAssertLessThan(rest.scale, 1, "a pinched page must not grow again on its way to a wide card")
        XCTAssertLessThanOrEqual(held.landing(on: page, page: page).scale, 1)
        XCTAssertEqual(page.midX + rest.scale * (center.x - page.midX) + rest.offset.width, card.midX, accuracy: 0.01)
        XCTAssertEqual(page.midY + rest.scale * (center.y - page.midY) + rest.offset.height, card.midY, accuracy: 0.01)
        XCTAssertEqual(page.width * MaayanotReaderPinch.none.landing(on: card, page: page).scale, card.width, accuracy: 0.01,
                       "the Back button and opening use the card's width")
        XCTAssertEqual(MaayanotReaderPinch.none.center(of: page), CGPoint(x: page.midX, y: page.midY))
    }

    /// UIKit draws the reader's bottom bar outside the moving page: buttons shown on the way stand over the
    /// library, and buttons that wait for the spring's invisible end leave the bar empty over a still page.
    func testThePageCountsAsLandedOnlyWhileItStandsStill() async throws {
        let model = StageModel()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Stage(model: model))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(200))
        let opened = CACurrentMediaTime()
        model.isOpen = true
        try await wait("the page to land") { model.seen.last == true }
        XCTAssertEqual(model.seen, [false, true], "opening")
        XCTAssertEqual(model.buttons.map(\.shown), [false, true], "the bar's buttons, opening")
        let shown = try XCTUnwrap(model.buttons.last?.at), landed = try XCTUnwrap(model.landedAt)
        XCTAssertGreaterThan(shown - opened, 0.4, "the buttons came while the page was on its way")
        XCTAssertLessThan(shown, landed, "the buttons waited for the spring's end")
        model.isOpen = false
        try await wait("the page to leave") { model.isGone }
        XCTAssertEqual(model.seen, [false, true, false], "closing")
        XCTAssertEqual(model.buttons.map(\.shown), [false, true, false], "the bar's buttons, closing")
    }

    @MainActor @Observable
    final class StageModel {
        var isOpen = false
        @ObservationIgnored var seen: [Bool] = []
        @ObservationIgnored var buttons: [(shown: Bool, at: Double)] = []
        @ObservationIgnored var landedAt: Double?
        @ObservationIgnored var isGone = false
        @ObservationIgnored let zoom = MaayanotReaderZoom()
    }

    private struct Stage: View {
        let model: StageModel
        var body: some View {
            MaayanotReaderStage(isOpen: model.isOpen, zoom: model.zoom) { Color.gray } reader: { Page(model: model) }
        }
    }

    private struct Page: View {
        let model: StageModel
        @Environment(\.maayanotReaderHasLanded) private var hasLanded
        @Environment(\.maayanotReaderShowsBarButtons) private var showsButtons
        var body: some View {
            Color.white
                .onChange(of: hasLanded, initial: true) {
                    model.seen.append(hasLanded)
                    if hasLanded { model.landedAt = CACurrentMediaTime() }
                }
                .onChange(of: showsButtons, initial: true) { model.buttons.append((showsButtons, CACurrentMediaTime())) }
                .onDisappear { model.isGone = true }
        }
    }

    func testARowCountsOnlyWhereItIsOnScreen() {
        let rows = SearchRowFrames()
        rows.list = CGRect(x: 0, y: 100, width: 800, height: 900)
        rows.parts["row"] = [.found: CGRect(x: 20, y: 400, width: 760, height: 90)]
        XCTAssertEqual(rows.windowFrame(of: "row"), CGRect(x: 20, y: 400, width: 760, height: 90))
        rows.list.size.width = 1100
        XCTAssertNil(rows.windowFrame(of: "row"), "measured before a rotation")
        rows.list.size = CGSize(width: 800, height: 250)
        XCTAssertNil(rows.windowFrame(of: "row"), "below the list")
    }

    private func show(_ manager: iOSNavigationManager, tab: iOSTab) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Layout(manager: manager, tab: tab))
        window.makeKeyAndVisible()
        return window
    }

    private func open(_ work: String, id: Int, from mode: AppMode, with manager: iOSNavigationManager) {
        manager.openBook(BooksData(id: id, title: work, backendLocator: TextLocator(
            backend: .sefariaEmbedded, workKey: work, position: .canonicalRef("\(work) 1"))),
            options: OpenBookOptions(recordHistory: false, presentingMode: mode))
    }

    private final class Touch: UITouch {
        var touched: UIView?
        override var view: UIView? { touched }
    }

    private func pinchLeaves(in window: UIWindow) -> Bool {
        func all(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(all) }
        return all(window).flatMap { $0.gestureRecognizers ?? [] }.contains {
            $0.name == MaayanotReaderPinch.gestureName && $0.isEnabled
        }
    }

    private func wait(_ what: String, until done: () -> Bool) async throws {
        for _ in 0..<100 where !done() { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertTrue(done(), "waited 10 s for \(what)")
    }

    private func controllers<C: UIViewController>(_ type: C.Type, in window: UIWindow) -> [C] {
        func all(_ controller: UIViewController) -> [UIViewController] { [controller] + controller.children.flatMap(all) }
        return window.rootViewController.map(all)?.compactMap { $0 as? C } ?? []
    }
}
