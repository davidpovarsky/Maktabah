import SwiftUI
import UIKit
import XCTest
@testable import Maayanot

/// The contents screen shows its structure picker (Chapters / Parasha) when a work has more than one
/// structure: visible, with a height, and not under the navigation bar. Both when the structures are there
/// from the start and when they arrive after the screen has appeared, and with the list scrolled to a
/// current chapter far down: as a list row the picker was off screen above it (Exodus 20, app 6).
@MainActor
final class TOCStructurePickerLayoutTests: XCTestCase {
    private func model(chapters: Int = 3) -> BookTOCViewModel {
        fill(BookTOCViewModel(connFactory: { BookConnection() }), chapters: chapters)
    }

    @discardableResult
    private func fill(_ model: BookTOCViewModel, chapters: Int) -> BookTOCViewModel {
        let nodes = (1...chapters).map { TOCNode(backendTitle: "Chapter \($0)", level: 1, sub: 0, id: 9_000 + $0) }
        // As the loader does: searching the contents reads the ranges, not the nodes.
        model.setTOCData(nodes: nodes)
        model.loadingStatus = .loaded
        return model
    }

    private let structures = [
        LibraryNavigationStructure(id: "primary", title: "Chapters", nodes: []),
        LibraryNavigationStructure(id: "Parasha", title: "Parasha", nodes: []),
    ]

    private func host(_ model: BookTOCViewModel, selectedId: Int? = nil, embedsNavigationStack: Bool) throws -> (UIWindow, UIViewController) {
        let view = iOSTOCView(tocViewModel: model, selectedId: selectedId, bookTitle: "Exodus",
                              embedsNavigationStack: embedsNavigationStack, onSelect: { (_: Int) in })
        // iOSTOCView reads the app's navigation manager from the environment, as in the app.
        let manager = iOSNavigationManager()
        let root: AnyView = embedsNavigationStack ? AnyView(view.environment(manager))
            : AnyView(NavigationStack { view }.environment(manager))
        return try show(root, width: 390)
    }

    private func show(_ root: AnyView, width: CGFloat) throws -> (UIWindow, UIViewController) {
        let controller = UIHostingController(rootView: root)
        // In the app's scene: without one nothing animates, so the list never scrolls to the current
        // chapter and a removed view never leaves (first run of these tests, build 7).
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: 700)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        return (window, controller)
    }

    private func picker(in view: UIView) -> UIView? {
        if view.accessibilityIdentifier == "toc-structure-picker" || view is UISegmentedControl { return view }
        for subview in view.subviews { if let found = picker(in: subview) { return found } }
        return nil
    }

    private func navigationBarBottom(in view: UIView) -> CGFloat {
        var bottom: CGFloat = 0
        func walk(_ v: UIView) {
            if let bar = v as? UINavigationBar, !bar.isHidden { bottom = max(bottom, bar.convert(bar.bounds, to: nil).maxY) }
            v.subviews.forEach(walk)
        }
        walk(view)
        return bottom
    }

    private func assertPickerVisible(_ window: UIWindow, _ label: String) async throws {
        var found: UIView?
        for _ in 0..<30 where found == nil {
            try await Task.sleep(for: .milliseconds(100))
            window.layoutIfNeeded()
            found = picker(in: window)
        }
        let control = try XCTUnwrap(found, "\(label): no structure picker in the contents screen")
        let frame = control.convert(control.bounds, to: nil)
        print("TOC-PICKER \(label): frame \(frame), bar bottom \(navigationBarBottom(in: window))")
        XCTAssertGreaterThan(frame.height, 0, "\(label): the picker has no height")
        XCTAssertGreaterThanOrEqual(frame.minY + 0.5, navigationBarBottom(in: window), "\(label): the picker is under the bar")
        XCTAssertTrue(window.bounds.contains(frame), "\(label): the picker is off screen")
        // A scrolling or paging ancestor cuts what lies outside it without moving the picker's frame.
        var ancestor = control.superview
        while let view = ancestor {
            if view.clipsToBounds {
                let clip = view.convert(view.bounds, to: nil).insetBy(dx: -0.5, dy: -0.5)
                XCTAssertTrue(clip.contains(frame), "\(label): \(type(of: view)) cuts the picker")
            }
            ancestor = view.superview
        }
        let hit = window.hitTest(CGPoint(x: frame.midX, y: frame.midY), with: nil)
        XCTAssertTrue(hit?.isDescendant(of: control) == true, "\(label): covered by \(String(describing: hit))")
    }

    /// The contents list, once it has scrolled to the current chapter.
    private func scrolledList(in window: UIWindow) async throws -> UICollectionView? {
        func lists(_ view: UIView) -> [UICollectionView] {
            ((view as? UICollectionView).map { [$0] } ?? []) + view.subviews.flatMap(lists)
        }
        for _ in 0..<30 {
            try await Task.sleep(for: .milliseconds(100))
            if let list = lists(window).first(where: { $0.contentOffset.y > 200 }) { return list }
        }
        return nil
    }

    func testPickerStaysVisibleWithTheListScrolledToAChapterFarDown() async throws {
        for embeds in [true, false] {
            let model = model(chapters: 40)
            model.navigationStructures = structures
            model.selectedStructureID = "primary"
            let (window, _) = try host(model, selectedId: 9_020, embedsNavigationStack: embeds)
            defer { window.isHidden = true }
            let list = try await scrolledList(in: window)
            XCTAssertNotNil(list, "the list did not open at the current chapter")
            try await assertPickerVisible(window, "scrolled, embedsNavigationStack \(embeds)")
        }
    }

    /// The list gets its size only 900 ms after it appeared, as in a slow opening: a scroll sent after a
    /// fixed 300 ms met no rows and the contents stayed at chapter 1 (iPad, app 7, one opening in four).
    func testListLaidOutLateStillOpensAtTheCurrentChapter() async throws {
        let model = model(chapters: 40)
        let gate = LayoutGate()
        let view = iOSTOCView(tocViewModel: model, selectedId: 9_020, bookTitle: "Exodus",
                              embedsNavigationStack: true, onSelect: { (_: Int) in })
        let (window, _) = try show(AnyView(GatedLayout(gate: gate, content: AnyView(view))
            .environment(iOSNavigationManager())), width: 390)
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(900))
        gate.isOpen = true
        let list = try await scrolledList(in: window)
        XCTAssertNotNil(list, "the list did not open at the current chapter")
    }

    func testPendingScrollWaitsForRowsAndRetriesUntilTheRowArrives() async throws {
        let scroll = ContentsSelectionScroll()
        var sent: [Int] = []
        scroll.request(20) { sent.append($0) }
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(sent, [], "no rows yet, whatever time has passed")
        scroll.listDidLayOut(content: CGSize(width: 320, height: 900), container: CGSize(width: 320, height: 700))
        scroll.listDidLayOut(content: CGSize(width: 320, height: 2000), container: CGSize(width: 320, height: 700))
        XCTAssertEqual(sent, [20, 20], "the row was missing from the first layout")
        scroll.listMoved(to: 100...800)
        scroll.row(20, midY: 1200)
        XCTAssertEqual(scroll.pendingID, 20, "below the visible part")
        scroll.row(20, midY: 450)
        scroll.listDidLayOut(content: CGSize(width: 320, height: 2100), container: CGSize(width: 320, height: 700))
        XCTAssertEqual(sent, [20, 20], "arrived: a later layout change does not move the list")
    }

    func testPendingScrollIsDroppedOnceTheReaderTakesOver() async throws {
        let scroll = ContentsSelectionScroll()
        var sent: [Int] = []
        scroll.request(20) { sent.append($0) }
        scroll.cancel()
        try await Task.sleep(for: .milliseconds(50))
        scroll.listDidLayOut(content: CGSize(width: 320, height: 2000), container: CGSize(width: 320, height: 700))
        XCTAssertEqual(sent, [])
        // A new structure asks for its own row; the old one is never sought again.
        scroll.request(20) { sent.append($0) }
        scroll.request(7) { sent.append($0) }
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(Set(sent), [7])
    }

    /// The real paged sidebar, opened as the app opens it: from the library page to the contents page.
    func testPickerStaysVisibleInThePagedSidebar() async throws {
        let book = BooksData(id: 9_100, book: "Exodus", archive: 0, muallif: 1)
        let tab = iOSNavigationManager.ReaderTab(id: UUID(), book: book, initialContentId: nil,
                                                 viewModel: ReaderViewModel(book: book))
        let model = fill(tab.viewModel.tocViewModel, chapters: 40)
        model.navigationStructures = structures
        model.selectedStructureID = "primary"
        let manager = iOSNavigationManager()
        manager.openTabs = [tab]
        manager.activeTabId = tab.id
        let coordinator = ReaderSidebarPageCoordinator()
        let sidebar = ReaderSidebarPager(coordinator: coordinator) { _ in
            List(0..<60, id: \.self) { Text("Book \($0)") }
        } contents: { _ in
            iOSTOCView(tocViewModel: model, selectedId: 9_020, bookTitle: "Exodus",
                       embedsNavigationStack: false, onSelect: { (_: Int) in })
        }
        let (window, _) = try show(AnyView(sidebar.environment(\.readerSidebarUsesSharedSearch, true)
            .environment(manager)), width: 320)
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertNil(picker(in: window), "the library page has no structure picker")
        coordinator.page = .contents
        let list = try await scrolledList(in: window)
        XCTAssertNotNil(list, "the list did not open at the current chapter")
        try await assertPickerVisible(window, "paged sidebar")
        coordinator.contentsQuery = "1"
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertNil(picker(in: window), "hidden while the contents are searched")
    }

    /// The iPhone's contents take the reader's place inside a screen pushed over the searchable library.
    /// Their own search field was folded to no height there, with its space left empty (app 8).
    /// On the iPad a narrow window uses this field too; a wide one searches from the sidebar's.
    func testSearchFieldShowsAndHidesThePickerWhenContentsReplaceTheReader() async throws {
        let model = model(chapters: 40)
        model.navigationStructures = structures
        model.selectedStructureID = "primary"
        let swap = ContentsSwap()
        let contents = iOSTOCView(tocViewModel: model, selectedId: 9_020, bookTitle: "Exodus",
                                  embedsNavigationStack: false, onSelect: { (_: Int) in })
        let (window, _) = try show(AnyView(SwappedContents(swap: swap, contents: AnyView(contents))
            .environment(iOSNavigationManager())), width: 390)
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(600))
        swap.isPushed = true
        try await Task.sleep(for: .milliseconds(1200))
        swap.showsContents = true
        let list = try await scrolledList(in: window)
        XCTAssertNotNil(list, "the list did not open at the current chapter")
        try await assertPickerVisible(window, "contents in the reader's place")

        func bars(_ view: UIView) -> [UISearchBar] {
            ((view as? UISearchBar).map { [$0] } ?? []) + view.subviews.flatMap(bars)
        }
        let prompt = String(localized: "Search Contents")
        let bar = try XCTUnwrap(bars(window).first { $0.searchTextField.placeholder == prompt }, "no search field")
        let frame = bar.convert(bar.bounds, to: nil)
        XCTAssertGreaterThan(frame.height, 30, "the search field is folded")
        XCTAssertTrue(window.bounds.contains(frame), "the search field is off screen: \(frame)")
        let control = try XCTUnwrap(picker(in: window))
        XCTAssertLessThanOrEqual(frame.maxY, control.convert(control.bounds, to: nil).minY + 0.5)

        bar.searchTextField.text = "Chapter 7"
        bar.delegate?.searchBar?(bar, textDidChange: "Chapter 7")
        // The list on screen now, not the one from before the typing: SwiftUI may replace it.
        func rowCounts(_ view: UIView) -> [Int] {
            let own = (view as? UICollectionView).map { list in
                [(0..<list.numberOfSections).reduce(0) { $0 + list.numberOfItems(inSection: $1) }]
            } ?? []
            return own + view.subviews.flatMap(rowCounts)
        }
        for _ in 0..<30 where !rowCounts(window).contains(1) || picker(in: window) != nil {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertNil(picker(in: window), "hidden while the contents are searched")
        let counts = rowCounts(window)
        XCTAssertTrue(counts.contains(1) && !counts.contains(40), "only the chapter searched for: \(counts)")
    }

    func testPickerShowsWhenStructuresAreThereFromTheStart() async throws {
        for embeds in [true, false] {
            let model = model()
            model.navigationStructures = structures
            model.selectedStructureID = "primary"
            let (window, _) = try host(model, embedsNavigationStack: embeds)
            defer { window.isHidden = true }
            try await assertPickerVisible(window, "from the start, embedsNavigationStack \(embeds)")
        }
    }

    func testPickerShowsWhenStructuresArriveAfterTheScreenAppeared() async throws {
        for embeds in [true, false] {
            let model = model()
            let (window, _) = try host(model, embedsNavigationStack: embeds)
            defer { window.isHidden = true }
            try await Task.sleep(for: .milliseconds(300))
            model.navigationStructures = structures
            model.selectedStructureID = "primary"
            try await assertPickerVisible(window, "arriving later, embedsNavigationStack \(embeds)")
        }
    }
}

@MainActor @Observable
private final class ContentsSwap { var isPushed = false; var showsContents = false }

private struct SwappedContents: View {
    @Bindable var swap: ContentsSwap
    let contents: AnyView
    @State private var libraryQuery = ""
    var body: some View {
        // In tabs, as in the app. Without them the iPhone puts the contents'
        // field at the bottom of the screen, where it has no UISearchBar.
        TabView {
            Tab("Library", systemImage: "books.vertical") { library }
            Tab("Notes", systemImage: "quote.closing") { Text("Notes") }
        }
    }

    private var library: some View {
        NavigationStack {
            List { Text("Library") }
                .navigationTitle("Library")
                .navigationDestination(isPresented: $swap.isPushed) {
                    GeometryReader { _ in
                        if swap.showsContents { contents } else { Text("Reader") }
                    }
                    .navigationBarTitleDisplayMode(.inline)
                }
        }
        .searchable(text: $libraryQuery, placement: .toolbar)
    }
}

@MainActor @Observable
private final class LayoutGate { var isOpen = false }

private struct GatedLayout: View {
    let gate: LayoutGate
    let content: AnyView
    var body: some View { content.frame(height: gate.isOpen ? nil : 0) }
}
