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

    /// Whatever was on screen at submit stays for the first 300 ms: results,
    /// "no results", an error, the history; never another screen in between.
    func testTheScreenAtSubmitIsKeptWhateverItWas() {
        func kept(dirty: Bool = false, words: Bool = false, submitted: Bool = true, cancelled: Bool = false, count: Int = 0,
                  error: String? = nil, missing: Bool = false) -> Timing.Kept {
            Timing.screenAtSubmit(isDirty: dirty, wordsChanged: words, hasSubmitted: submitted, wasCancelled: cancelled,
                                  resultCount: count, errorMessage: error, packageMissing: missing)
        }
        XCTAssertEqual(kept(count: 12), .results)
        XCTAssertEqual(kept(), .noResults)
        XCTAssertEqual(kept(error: "The network is down"), .error("The network is down"))
        XCTAssertEqual(kept(missing: true), .missingIndex)
        XCTAssertEqual(kept(submitted: false), .history)
        XCTAssertEqual(kept(cancelled: true), .cancelled)
        // Changed settings, like edited words, keep the old results, dimmed.
        XCTAssertEqual(kept(dirty: true, count: 3), .outdatedResults)
        // Without results edited words show the start screen; changed settings
        // search again at once, so what was there stays until then.
        XCTAssertEqual(kept(dirty: true, words: true, count: 3), .outdatedResults)
        XCTAssertEqual(kept(dirty: true, words: true), .history)
        XCTAssertEqual(kept(dirty: true, words: true, error: "x"), .history)
        XCTAssertEqual(kept(dirty: true), .noResults)
        XCTAssertEqual(kept(dirty: true, error: "x"), .error("x"))
        XCTAssertEqual(kept(dirty: true, cancelled: true), .cancelled)
        // An empty or failed search is not turned into the history.
        XCTAssertNotEqual(kept(), .history)
        XCTAssertNotEqual(kept(error: "x"), .history)
    }

    /// Another sort or mode searches again by itself, once for several choices;
    /// edited words wait for the learner, and an open options sheet for its end.
    @MainActor
    func testChangedSettingsSearchAgainByThemselves() async throws {
        func answered() -> UnifiedSearchSessionController {
            let session = UnifiedSearchSessionController()
            session.showSavedResults([], query: "אמר", mode: .phrase, distance: 0)
            return session
        }
        func change(_ session: UnifiedSearchSessionController) {
            session.sefariaSortOrder = .canonical
            session.otzariaOrder = .relevance
            session.configurationDidChange()
        }
        let pause = Timing.settingsPause + .milliseconds(400)

        let session = answered()
        change(session)
        session.selectedBookIds = [1]
        session.configurationDidChange()
        XCTAssertEqual(session.submissionRevision, 0, "not before the learner has finished choosing")
        try await Task.sleep(for: pause)
        XCTAssertEqual(session.submissionRevision, 1, "one search for all the choices")
        XCTAssertFalse(session.resultsAreDirty)
        session.clearResults()

        let edited = answered()
        edited.query = "אמר רבי"
        edited.configurationDidChange()
        change(edited)
        try await Task.sleep(for: pause)
        XCTAssertEqual(edited.submissionRevision, 0, "half-typed words are not searched")

        let choosing = answered()
        choosing.showsAdvancedOptions = true
        change(choosing)
        try await Task.sleep(for: pause)
        XCTAssertEqual(choosing.submissionRevision, 0, "the options are still open")
        choosing.showsAdvancedOptions = false
        choosing.searchAgainForSettings()
        try await Task.sleep(for: pause)
        XCTAssertEqual(choosing.submissionRevision, 1)
        choosing.clearResults()
    }

    func testReduceMotionKeepsTheMagnifierStillAndResultsAppearAtOnce() {
        XCTAssertFalse(Timing.lensMoves(isSearching: true, reduceMotion: true))
        XCTAssertEqual(Timing.reveal(placeholdersShownFor: .milliseconds(100), reduceMotion: true),
                       .replace(after: .milliseconds(300)))
        XCTAssertEqual(Timing.reveal(placeholdersShownFor: nil, reduceMotion: true), .replace(after: .zero))
    }

    // MARK: The order of screens

    /// Runs one search as the search view does, and collects every arrangement
    /// of its layers. `answerAfter` counts from the submission.
    @MainActor
    private func screens(from old: Timing.Kept, answerAfter: Duration, answer: Timing.Kept = .results,
                         reduceMotion: Bool = false) async -> [SearchLayers] {
        let motion = GlobalSearchMotion(), held = HeldScreen(old)
        var isSearching = true
        var seen: [SearchLayers] = []
        func look() {
            // As the session: an answer releases the old screen, unless it is leaving.
            let layers = SearchLayers(phase: motion.phase, isSearching: isSearching, isInterrupted: false,
                                      held: held.screen, current: isSearching ? .noResults : answer)
            if seen.last != layers { seen.append(layers) }
        }
        look()
        let search = Task { await motion.follow(isSearching: true, isInterrupted: false, reduceMotion: reduceMotion, held: held) }
        let clock = ContinuousClock(), start = clock.now
        while clock.now - start < answerAfter { look(); try? await Task.sleep(for: .milliseconds(2)) }
        search.cancel()
        isSearching = false
        held.answered()
        look()
        let reveal = Task { await motion.follow(isSearching: false, isInterrupted: false, reduceMotion: reduceMotion, held: held) }
        let end = clock.now
        while clock.now - end < .seconds(1.2) { look(); try? await Task.sleep(for: .milliseconds(2)) }
        await reveal.value
        look()
        return seen
    }

    @MainActor
    func testNoOtherScreenAndNoEmptyMomentBetweenTwoSearches() async {
        // 350 and 450 ms: the answer comes while the old screen still fades.
        for old in [Timing.Kept.outdatedResults, .results, .noResults, .history] {
            for delay in [120, 350, 450, 900] {
                for reduceMotion in [false, true] {
                    let seen = await screens(from: old, answerAfter: .milliseconds(delay), reduceMotion: reduceMotion)
                    let name = "\(old), \(delay) ms, Reduce Motion \(reduceMotion)"
                    XCTAssertTrue(seen.allSatisfy { $0.placeholders || ($0.front != nil && $0.frontIsVisible) }, "Empty: " + name)
                    let fronts = seen.compactMap(\.front)
                    XCTAssertTrue(fronts.allSatisfy { $0 == old || $0 == .results }, "Another screen: " + name)
                    XCTAssertEqual(seen.first?.front, old, name)
                    XCTAssertEqual(seen.last, SearchLayers(phase: .rest, isSearching: false, isInterrupted: false,
                                                           held: nil, current: .results), name)
                    XCTAssertEqual(seen.contains(where: \.placeholders), delay >= 300, name)
                }
            }
        }
    }

    @MainActor
    func testThePlaceholdersStayUntilTheAnswerCoversThemAndTheMagnifierMovesUntilThen() async throws {
        let seen = await screens(from: .outdatedResults, answerAfter: .milliseconds(900))
        let first = try XCTUnwrap(seen.firstIndex(where: \.placeholders)), last = try XCTUnwrap(seen.lastIndex(where: \.placeholders))
        // One unbroken stretch: a second copy would draw an empty first frame.
        XCTAssertTrue(seen[first...last].allSatisfy(\.placeholders))
        // In place under the solid old screen before it fades, and the answer
        // in place over them before it is seen.
        XCTAssertEqual(seen[first].front, .outdatedResults)
        XCTAssertTrue(seen[first].frontIsVisible)
        XCTAssertEqual(seen[last].front, .results)
        XCTAssertTrue(seen[last].frontIsVisible)
        let answer = try XCTUnwrap(seen.firstIndex { $0.front == .results })
        XCTAssertFalse(seen[answer].frontIsVisible)
        // The magnifier outlives the engine's end, until the answer is seen.
        XCTAssertTrue(seen[...answer].allSatisfy(\.lensMoves))
        XCTAssertFalse(try XCTUnwrap(seen.last).lensMoves)
    }

    @MainActor
    func testStopAndAnEditShowTheirScreenAtOnceInEveryPhase() {
        for phase in [GlobalSearchMotion.Phase.rest, .placing, .leaving, .waiting, .arriving, .covering, .settling] {
            for screen in [Timing.Kept.cancelled, .outdatedResults] {
                let layers = SearchLayers(phase: phase, isSearching: false, isInterrupted: true, held: .results, current: screen)
                XCTAssertEqual(layers.front, screen)
                XCTAssertTrue(layers.frontIsVisible)
                XCTAssertFalse(layers.placeholders)
                XCTAssertFalse(layers.lensMoves)
            }
        }
    }

    @MainActor
    func testTheHeaderSaysStillSearchingAfter5SecondsUntilTheAnswer() async {
        let motion = GlobalSearchMotion(), held = HeldScreen(.history)
        await motion.follow(isSearching: true, isInterrupted: false, reduceMotion: false, held: held)
        XCTAssertTrue(motion.stillSearching)
        XCTAssertEqual(motion.phase, .waiting)
        await motion.follow(isSearching: false, isInterrupted: true, reduceMotion: false, held: held)
        XCTAssertFalse(motion.stillSearching)
        XCTAssertEqual(motion.phase, .rest)
    }

    /// The run of an older search is cancelled and may no longer move anything.
    @MainActor
    func testACancelledRunMovesNothing() async {
        let motion = GlobalSearchMotion(), held = HeldScreen(.results)
        let old = Task { await motion.follow(isSearching: true, isInterrupted: false, reduceMotion: false, held: held) }
        try? await Task.sleep(for: .milliseconds(100))
        old.cancel()
        await old.value
        XCTAssertEqual(motion.phase, .rest)
        XCTAssertEqual(held.screen, .results)
    }
}

/// The part of the session that keeps the old screen.
@MainActor
private final class HeldScreen: SearchHeldScreen {
    private(set) var screen: SearchPlaceholderTiming.Kept?
    private var isLeaving = false
    init(_ screen: SearchPlaceholderTiming.Kept) { self.screen = screen }
    func answered() { if !isLeaving { screen = nil } }
    func keepUntilReleased() { isLeaving = true }
    func releaseHeldResults() { isLeaving = false; screen = nil }
}
