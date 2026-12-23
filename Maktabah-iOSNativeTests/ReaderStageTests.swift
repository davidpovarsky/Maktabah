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

    private func wait(_ what: String, until done: () -> Bool) async throws {
        for _ in 0..<100 where !done() { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertTrue(done(), "waited 10 s for \(what)")
    }

    private func controllers<C: UIViewController>(_ type: C.Type, in window: UIWindow) -> [C] {
        func all(_ controller: UIViewController) -> [UIViewController] { [controller] + controller.children.flatMap(all) }
        return window.rootViewController.map(all)?.compactMap { $0 as? C } ?? []
    }
}
