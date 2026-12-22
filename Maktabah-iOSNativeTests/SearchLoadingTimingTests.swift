import XCTest
@testable import Maktabah

/// The timing of a running search, as in the owner-approved demo
/// (docs/FORK_DECISIONS.md, "Search animation", 2026-12-22).
final class SearchLoadingTimingTests: XCTestCase {
    typealias Timing = SearchPlaceholderTiming

    func testUnder300MillisecondsNothingChangesAndResultsReplaceAtOnce() {
        XCTAssertEqual(Timing.stage(after: .zero), .quiet)
        XCTAssertEqual(Timing.stage(after: .milliseconds(299)), .quiet)
        // No placeholder was shown: the answer replaces the old results at once.
        XCTAssertEqual(Timing.reveal(placeholdersShownFor: nil, reduceMotion: false), .replace(after: .zero))
    }

    func testAfter300MillisecondsPlaceholdersThenOneFadeAfterTheirMinimum() {
        XCTAssertEqual(Timing.stage(after: .milliseconds(300)), .placeholders)
        XCTAssertEqual(Timing.stage(after: .milliseconds(4999)), .placeholders)
        // Shown 100 ms: wait the rest of the 400 ms, then one 0.25 s fade.
        XCTAssertEqual(Timing.reveal(placeholdersShownFor: .milliseconds(100), reduceMotion: false),
                       .fade(after: .milliseconds(300), seconds: 0.25))
        // Shown long enough: fade at once.
        XCTAssertEqual(Timing.reveal(placeholdersShownFor: .seconds(2), reduceMotion: false),
                       .fade(after: .zero, seconds: 0.25))
    }

    func testAfter5SecondsTheHeaderSaysStillSearching() {
        XCTAssertEqual(Timing.stage(after: .seconds(5)), .stillSearching)
        XCTAssertEqual(Timing.stage(after: .seconds(40)), .stillSearching)
    }

    func testStopOrAnyEndPutsTheMagnifierToRest() {
        XCTAssertFalse(Timing.lensMoves(isSearching: false, reduceMotion: false))
        XCTAssertTrue(Timing.lensMoves(isSearching: true, reduceMotion: false))
        // The circle starts and ends at its place, so it can glide back from anywhere.
        let start = Timing.lensOffset(at: 0), end = Timing.lensOffset(at: Timing.lensRound)
        XCTAssertEqual(start.x, 0, accuracy: 1e-9); XCTAssertEqual(start.y, 0, accuracy: 1e-9)
        XCTAssertEqual(end.x, 0, accuracy: 1e-9); XCTAssertEqual(end.y, 0, accuracy: 1e-9)
        XCTAssertEqual(Timing.lensReturn, 0.22)
    }

    func testTheCircleIsSmallAndNeverLeavesItsBounds() {
        var minX = 0.0, maxX = 0.0, minY = 0.0, maxY = 0.0
        for step in 0...120 {
            let point = Timing.lensOffset(at: Double(step) / 120 * Timing.lensRound)
            minX = min(minX, point.x); maxX = max(maxX, point.x); minY = min(minY, point.y); maxY = max(maxY, point.y)
        }
        XCTAssertEqual(maxX, 3, accuracy: 0.01); XCTAssertEqual(minX, -3, accuracy: 0.01)
        XCTAssertEqual(minY, -4, accuracy: 0.01); XCTAssertEqual(maxY, 0, accuracy: 0.01)
        XCTAssertEqual(Timing.lensRound, 1.2)
    }

    func testALateAnswerOfAReplacedQueryChangesNothing() {
        XCTAssertTrue(Timing.isCurrent(run: 7, latest: 7))
        XCTAssertFalse(Timing.isCurrent(run: 6, latest: 7))
    }

    func testReduceMotionKeepsTheMagnifierStillAndResultsAppearAtOnce() {
        XCTAssertFalse(Timing.lensMoves(isSearching: true, reduceMotion: true))
        XCTAssertEqual(Timing.reveal(placeholdersShownFor: .milliseconds(100), reduceMotion: true),
                       .replace(after: .milliseconds(300)))
        XCTAssertEqual(Timing.reveal(placeholdersShownFor: nil, reduceMotion: true), .replace(after: .zero))
    }
}
