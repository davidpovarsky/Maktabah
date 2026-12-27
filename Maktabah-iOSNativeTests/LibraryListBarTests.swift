import Combine
import SwiftUI
import UIKit
import XCTest
@testable import Maayanot

/// The library and the notes are UIKit lists inside a SwiftUI navigation stack. The bar follows such a list
/// only while no other UIKit view lies behind it: with one there, rows were printed over the search field
/// (build 13). The app's invisible screen markers therefore stand in front (`markerInFrontOfList`).
@MainActor
final class LibraryListBarTests: XCTestCase {
    private struct Rows: UIViewControllerRepresentable {
        final class Controller: UIViewController {
            private var source: UICollectionViewDiffableDataSource<Int, Int>?
            override func viewDidLoad() {
                super.viewDidLoad()
                // As the library and the notes do: a list paints its own background over the view's.
                var style = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
                style.backgroundColor = .appBackground
                let layout = UICollectionViewCompositionalLayout.list(using: style)
                let list = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
                list.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                list.backgroundColor = .appBackground
                view.addSubview(list)
                let cell = UICollectionView.CellRegistration<UICollectionViewListCell, Int> { cell, _, row in
                    var content = cell.defaultContentConfiguration()
                    content.text = "Row \(row)"
                    cell.contentConfiguration = content
                }
                source = .init(collectionView: list) {
                    $0.dequeueConfiguredReusableCell(using: cell, for: $1, item: $2)
                }
                var rows = NSDiffableDataSourceSnapshot<Int, Int>()
                rows.appendSections([0])
                rows.appendItems(Array(0..<60))
                source?.apply(rows, animatingDifferences: false)
            }
        }
        func makeUIViewController(context: Context) -> Controller { Controller() }
        func updateUIViewController(_ controller: Controller, context: Context) {
            controller.leaveRoom(forRowAbove: context.environment.heightOfRowAboveList)
        }
    }

    private struct Marker: UIViewRepresentable {
        func makeUIView(context: Context) -> UIView { UIView() }
        func updateUIView(_ view: UIView, context: Context) {}
    }

    private func views<V: UIView>(_ type: V.Type, in view: UIView) -> [V] {
        ((view as? V).map { [$0] } ?? []) + view.subviews.flatMap { views(type, in: $0) }
    }

    /// The field in the wide bar was wider than its room and lay under the bar's other buttons.
    func testTheSearchFieldNeverReachesTheBarsButtons() {
        typealias Room = LibrarySearchFieldRoom
        for window in stride(from: CGFloat(600), through: 1400, by: 5) {
            for buttons in 1...5 {
                let width = Room.width(window: window, buttonsBesideMenu: buttons)
                let room = window - Room.leadingSide - Room.menu - Room.button * CGFloat(buttons)
                XCTAssertTrue(width <= room || width == Room.magnifierOnly, "\(window) pt, \(buttons) buttons: \(width)")
            }
        }
        XCTAssertEqual(Room.width(window: 1366, buttonsBesideMenu: 1), 440)
    }

    func testTheBarFollowsTheListUnderAMarker() async throws {
        let page = NavigationStack {
            Rows().ignoresSafeArea().markerInFrontOfList { Marker() }
                .navigationTitle("Library")
                .navigationBarTitleDisplayMode(.large)
        }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        window.rootViewController = UIHostingController(rootView: page)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(1))
        let list = try XCTUnwrap(views(UICollectionView.self, in: window).first)
        let bar = try XCTUnwrap(views(UINavigationBar.self, in: window).first)
        list.setContentOffset(CGPoint(x: 0, y: -list.adjustedContentInset.top), animated: false)
        try await Task.sleep(for: .milliseconds(300))
        let atRest = bar.frame.height
        for step in 1...30 {
            list.setContentOffset(CGPoint(x: 0, y: list.contentOffset.y + CGFloat(10)), animated: false)
            if step.isMultiple(of: 5) { try await Task.sleep(for: .milliseconds(50)) }
        }
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertLessThan(bar.frame.height, atRest - 20, "the large title stayed over the rows")
    }

    /// The row that names a place ("not found" too) lay over the only book a search had found.
    func testTheRowAboveTheListDoesNotCoverTheFirstBook() async throws {
        final class Typed: ObservableObject { @Published var rowHeight: CGFloat = 0 }
        struct Page: View {
            @ObservedObject var typed: Typed
            var body: some View {
                NavigationStack {
                    Rows().ignoresSafeArea()
                        .rowAboveUIKitList { Color.red.frame(height: typed.rowHeight) }
                        .navigationTitle("Library")
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
        }
        let typed = Typed()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        window.rootViewController = UIHostingController(rootView: Page(typed: typed))
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(1))
        let list = try XCTUnwrap(views(UICollectionView.self, in: window).first)
        func firstRowTop() throws -> CGFloat {
            let cell = try XCTUnwrap(list.cellForItem(at: IndexPath(item: 0, section: 0)))
            return cell.convert(cell.bounds, to: window).minY
        }
        let before = try firstRowTop()
        typed.rowHeight = 76
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(try firstRowTop(), before + 76, accuracy: 1)
        typed.rowHeight = 0
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(try firstRowTop(), before, accuracy: 1)
    }

    /// Notes and History opened with the small title and showed the large one only after a pull (builds 13 to 17).
    func testATabOpensWithItsLargeTitleAndStillFollowsTheList() async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone)
        let page = NavigationStack {
            Rows().ignoresSafeArea()
                .navigationTitle("Notes")
                .opensWithLargeTitle()
                .pageColouredBar()
        }
        .searchable(text: .constant(""), placement: .navigationBarDrawer(displayMode: .always))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        window.rootViewController = UIHostingController(rootView: page)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(1))
        let list = try XCTUnwrap(views(UICollectionView.self, in: window).first)
        let bar = try XCTUnwrap(views(UINavigationBar.self, in: window).first)
        let opened = bar.frame.height
        XCTAssertGreaterThan(opened, 140, "opened with the small title")
        for step in 1...30 {
            list.setContentOffset(CGPoint(x: 0, y: list.contentOffset.y + CGFloat(10)), animated: false)
            if step.isMultiple(of: 5) { try await Task.sleep(for: .milliseconds(50)) }
        }
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertLessThan(bar.frame.height, opened - 20, "the large title stayed over the rows")
    }

    /// The system's hard edge gave the bar a lighter band with a line, also at rest (build 15); the soft one left
    /// rows readable behind the search field.
    func testTheIPhonesBarIsOneSurfaceWithThePage() async throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone)
        let page = NavigationStack {
            Rows().ignoresSafeArea()
                .navigationTitle("Library")
                .pageColouredBar()
        }
        .searchable(text: .constant(""), placement: .navigationBarDrawer(displayMode: .always))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        window.rootViewController = UIHostingController(rootView: page)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(1))
        let list = try XCTUnwrap(views(UICollectionView.self, in: window).first)
        let bar = try XCTUnwrap(views(UINavigationBar.self, in: window).first)

        func colours() throws -> (CGFloat, CGFloat) -> [Int] {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.preferredRange = .standard
            let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let picture = try XCTUnwrap(image.cgImage)
            let width = picture.width, height = picture.height
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            let context = try XCTUnwrap(CGContext(
                data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            context.flush()
            let pixels = bytes
            return { x, y in (0..<3).map { Int(pixels[(Int(y) * width + Int(x)) * 4 + $0]) } }
        }
        func assertSame(_ one: [Int], _ other: [Int], _ message: String) {
            XCTAssertLessThanOrEqual(zip(one, other).map { abs($0 - $1) }.max() ?? 255, 3, "\(message): \(one), \(other)")
        }

        // The system starts this page with the small title. Pulled down, as by a finger, it opens the large one.
        for _ in 0..<4 where bar.frame.height < 140 {
            list.setContentOffset(CGPoint(x: 0, y: -list.adjustedContentInset.top - 60), animated: false)
            try await Task.sleep(for: .milliseconds(500))
        }
        XCTAssertGreaterThan(bar.frame.height, 140, "no room for a large title")

        for scrolled in [false, true] {
            list.setContentOffset(CGPoint(x: 0, y: -list.adjustedContentInset.top + (scrolled ? 420 : 0)), animated: false)
            try await Task.sleep(for: .milliseconds(600))
            let colour = try colours()
            let edge = bar.convert(bar.bounds, to: window).maxY
            if !scrolled {
                // An opaque bar has the right colour too, and hid the large title behind it (build 16).
                let field = try XCTUnwrap(views(UISearchTextField.self, in: window).first)
                let top = field.convert(field.bounds, to: window).minY
                var written = 0
                for y in stride(from: top - 48, to: top - 6, by: 1) {
                    for x in stride(from: CGFloat(16), to: 374, by: 1)
                    where (zip(colour(x, y), colour(3, edge + 60)).map { abs($0 - $1) }.max() ?? 0) > 100 { written += 1 }
                }
                XCTAssertGreaterThan(written, 200, "no large title above the search field")
            }
            // The margin beside the rows, from above the bar's lower edge to below it.
            for y in stride(from: edge - 30, through: edge + 30, by: 1) {
                assertSame(colour(3, y), colour(3, edge + 60), "scrolled \(scrolled), y \(y)")
            }
            // Just under the search field, where the rows pass.
            for x in stride(from: CGFloat(30), to: 360, by: 5) {
                assertSame(colour(x, edge - 2), colour(3, edge + 60), "scrolled \(scrolled), x \(x)")
            }
        }
    }

    /// The Settings row lies on the sidebar's own surface: the list is masked above it and the system's block is off,
    /// also while the list scrolls. Without the sidebar the list is as it was.
    func testTheSidebarsListFadesOutAboveSettings() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 600, height: 700)
        window.isHidden = false
        defer { window.isHidden = true }
        // The system's own arrangement: the list fills the sidebar, and the bar lies beside it, in front.
        let sidebar = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 700))
        let list = UICollectionView(frame: sidebar.bounds, collectionViewLayout: UICollectionViewFlowLayout())
        let bar = UIView(frame: CGRect(x: 0, y: 600, width: 320, height: 100))
        let probe = MaayanotSidebarListFade.Probe(frame: bar.bounds)
        probe.rowTop = 20
        bar.addSubview(probe)
        sidebar.addSubview(list)
        sidebar.addSubview(bar)
        window.addSubview(sidebar)
        window.layoutIfNeeded()

        func checkFade(height: CGFloat, bar top: CGFloat) throws {
            let mask = try XCTUnwrap(list.mask)
            XCTAssertEqual(mask.frame, list.bounds)
            let places = try XCTUnwrap((mask.layer as? CAGradientLayer)?.locations).map { $0.doubleValue * height }
            XCTAssertEqual(places[0], top - MaayanotSidebarListFade.Probe.reach, accuracy: 0.5)
            XCTAssertEqual(places[1], top + 20, accuracy: 0.5)
        }
        XCTAssertTrue(list.bottomEdgeEffect.isHidden)
        try checkFade(height: 700, bar: 600)
        list.contentOffset.y = 150
        try checkFade(height: 700, bar: 600)
        // The iPad is turned.
        bar.frame.origin.y = 400
        list.frame.size.height = 500
        try checkFade(height: 500, bar: 400)

        bar.removeFromSuperview()
        XCTAssertNil(list.mask)
        XCTAssertFalse(list.bottomEdgeEffect.isHidden)
    }
}
