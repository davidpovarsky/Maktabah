import SwiftUI
import UIKit
import XCTest
@testable import Maktabah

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
                let layout = UICollectionViewCompositionalLayout.list(using: .init(appearance: .insetGrouped))
                let list = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
                list.autoresizingMask = [.flexibleWidth, .flexibleHeight]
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
        func updateUIViewController(_ controller: Controller, context: Context) {}
    }

    private struct Marker: UIViewRepresentable {
        func makeUIView(context: Context) -> UIView { UIView() }
        func updateUIView(_ view: UIView, context: Context) {}
    }

    private func views<V: UIView>(_ type: V.Type, in view: UIView) -> [V] {
        ((view as? V).map { [$0] } ?? []) + view.subviews.flatMap { views(type, in: $0) }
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
}
