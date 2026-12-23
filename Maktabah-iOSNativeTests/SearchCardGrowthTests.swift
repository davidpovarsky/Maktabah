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
}
