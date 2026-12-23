import SwiftUI
import XCTest
@testable import Maktabah

/// A growing row of a search place shows `progress` of its full height, so the
/// List gets a new height in every frame of the spring and the rows below and
/// the found line move with it (docs/FORK_DECISIONS.md, "Search cards open in rows").
final class SearchCardGrowthTests: XCTestCase {
    func testHeightFollowsProgress() {
        XCTAssertEqual(SearchCardGrowth.height(progress: 0, fullHeight: 120), 0)
        XCTAssertEqual(SearchCardGrowth.height(progress: 0.25, fullHeight: 120), 30)
        XCTAssertEqual(SearchCardGrowth.height(progress: 1, fullHeight: 120), 120)
    }

    func testIntermediateFramesAreNeitherStartNorEnd() {
        // A jump would be 0 then 120; a spring passes through values in between.
        let steps = (1..<10).map { SearchCardGrowth.height(progress: Double($0) / 10, fullHeight: 120) }
        XCTAssertTrue(steps.allSatisfy { $0 > 0 && $0 < 120 })
        XCTAssertEqual(steps, steps.sorted())
    }

    func testAnOvershootingSpringNeverShowsMoreOrLessThanTheContent() {
        XCTAssertEqual(SearchCardGrowth.height(progress: 1.08, fullHeight: 120), 120)
        XCTAssertEqual(SearchCardGrowth.height(progress: -0.05, fullHeight: 120), 0)
    }

    /// Each folded row took about 20 pt, which left blank card under the text:
    /// the List makes room around the baselines of the hidden lines.
    @MainActor
    func testAFoldedRowTakesNoRoomInTheList() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: List {
            Section {
                Color.gray.frame(height: 40).listRowInsets(EdgeInsets())
                SearchCardGrowingRow(shown: false) {
                    VStack { Text(verbatim: "a"); Text(verbatim: "b").frame(minHeight: 44) }
                }
                .listRowInsets(EdgeInsets())
                Color.gray.frame(height: 40).listRowInsets(EdgeInsets())
            }
        }
        .searchCardList())
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        var rows: UICollectionView?
        for _ in 0..<50 where rows?.numberOfSections != 1 {
            try await Task.sleep(for: .milliseconds(100))
            rows = window.rootViewController.flatMap { Self.collectionView(in: $0.view) }
        }
        try await Task.sleep(for: .milliseconds(500))
        let list = try XCTUnwrap(rows)
        let folded = try XCTUnwrap(list.layoutAttributesForItem(at: IndexPath(item: 1, section: 0)))
        XCTAssertEqual(folded.frame.height, 0, accuracy: 1)
    }

    @MainActor
    private static func collectionView(in view: UIView) -> UICollectionView? {
        view as? UICollectionView ?? view.subviews.lazy.compactMap { collectionView(in: $0) }.first
    }
}
