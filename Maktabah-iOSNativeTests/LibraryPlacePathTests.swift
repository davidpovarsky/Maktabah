import SwiftUI
import XCTest
@testable import Maktabah

/// "The path to the place" in the library search (docs/FORK_DECISIONS.md,
/// "Library place lookup: the path to the place", owner's choice 2026-12-23).
@MainActor
final class LibraryPlacePathTests: XCTestCase {
    private let exodus = LibraryPlaceBook(workKey: "Exodus", title: "שמות", path: ["תנ״ך", "תורה"])
    private let genesis = LibraryPlaceBook(workKey: "Genesis", title: "בראשית", path: ["תנ״ך", "תורה"])
    private let start = Date(timeIntervalSinceReferenceDate: 1000)

    private func answer(_ book: LibraryPlaceBook, _ id: String = "20") -> LibraryPlaceAnswer {
        .init(id: book.workKey + id, book: book, title: book.title + " כ׳")
    }

    /// A lookup of a typed text whose book is known, `elapsed` after typing.
    private func waiting(_ book: LibraryPlaceBook?, _ elapsed: Duration) -> LibraryPlaceProgress {
        var progress = LibraryPlaceProgress()
        progress.begin()
        progress.recognised(book, at: start)
        progress.waited(elapsed, at: start)
        return progress
    }

    // MARK: Times

    func testUnder300MillisecondsNothingIsShownAndAnAnswerIsSimplyThere() {
        var progress = waiting(exodus, .milliseconds(299))
        XCTAssertEqual(progress.screen, .nothing)
        XCTAssertFalse(progress.fill(for: answer(exodus)), "no path to fill")
        progress.finish(.place(answer(exodus)))
        XCTAssertEqual(progress.screen, .place(answer(exodus)))
        XCTAssertTrue(progress.opensPlace)
    }

    func testFrom300MillisecondsThePathAndFrom5SecondsStillLooking() {
        var progress = waiting(exodus, .milliseconds(300))
        XCTAssertEqual(progress.screen, .path(exodus))
        XCTAssertFalse(progress.isStillLooking)
        progress.waited(.seconds(5), at: start.addingTimeInterval(5))
        XCTAssertTrue(progress.isStillLooking)
        XCTAssertEqual(progress.screen, .path(exodus))
        XCTAssertEqual(progress.pathStart, start, "the 5 s text does not write the path again")
    }

    func testAnswerFillsThePathThenReplacesIt() {
        var progress = waiting(exodus, .seconds(1))
        XCTAssertTrue(progress.fill(for: answer(exodus)))
        XCTAssertTrue(progress.isFilled)
        XCTAssertEqual(progress.screen, .path(exodus))
        XCTAssertFalse(progress.opensPlace)
        progress.finish(.place(answer(exodus)))
        XCTAssertEqual(progress.screen, .place(answer(exodus)))
        XCTAssertFalse(progress.isFilled)
        XCTAssertEqual(LibraryPlaceProgress.filledHold, .milliseconds(140))
        XCTAssertEqual(LibraryPlaceProgress.crossfade, 0.22)
    }

    // MARK: Typing on

    func testTypingOnInTheSameBookDoesNotWriteThePathAgain() {
        var progress = waiting(exodus, .milliseconds(300))
        progress.begin()
        XCTAssertEqual(progress.screen, .path(exodus), "the path stays while the next letter is looked up")
        progress.recognised(exodus, at: start.addingTimeInterval(1))
        progress.waited(.milliseconds(300), at: start.addingTimeInterval(1.3))
        XCTAssertEqual(progress.pathStart, start)

        // After an answer too: the finished row has already shown this path.
        progress.finish(.place(answer(exodus)))
        progress.begin()
        XCTAssertFalse(progress.opensPlace, "the older place is not the answer to the newer text")
        progress.recognised(exodus, at: start.addingTimeInterval(4))
        XCTAssertEqual(progress.screen, .place(answer(exodus)), "nothing else in the first 300 ms")
        progress.waited(.milliseconds(300), at: start.addingTimeInterval(4.3))
        XCTAssertEqual(progress.screen, .path(exodus))
        XCTAssertEqual(progress.pathStart, start)
    }

    func testAnotherBookTypedStartsItsOwnPath() {
        var progress = waiting(exodus, .milliseconds(300))
        progress.begin()
        progress.recognised(genesis, at: start.addingTimeInterval(1))
        XCTAssertEqual(progress.screen, .path(genesis))
        XCTAssertEqual(progress.pathStart, start.addingTimeInterval(1))
    }

    // MARK: Honesty about the book

    func testAnUnknownBookShowsThePlaceholderNotAGuess() {
        XCTAssertEqual(waiting(nil, .milliseconds(300)).screen, .shimmer)
        // Recognised late, when the catalogue's index has just been made.
        var late = waiting(nil, .milliseconds(300))
        late.recognised(exodus, at: start.addingTimeInterval(0.5))
        XCTAssertEqual(late.screen, .path(exodus))
        XCTAssertEqual(late.pathStart, start.addingTimeInterval(0.5))
    }

    func testAnAnswerInAnotherBookReplacesThePathWithoutFillingIt() {
        var progress = waiting(exodus, .seconds(1))
        XCTAssertFalse(progress.fill(for: answer(genesis)), "the shown path did not lead there")
        progress.finish(.place(answer(genesis)))
        XCTAssertEqual(progress.screen, .place(answer(genesis)))
    }

    func testOnlyACertainBookIsRecognised() {
        func book(_ key: String, _ title: String) -> LibraryPlaceBook { .init(workKey: key, title: title, path: ["א"]) }
        let titles = LibraryPlaceBookMatch.titles([
            exodus, genesis, book("Berakhot", "ברכות"), book("I Samuel", "שמואל א"),
            book("one", "אהבת חסד"), book("two", "אהבת חסד"), exodus,
        ])
        func found(_ text: String) -> String? { LibraryPlaceBookMatch.book(for: text, in: titles)?.workKey }
        XCTAssertEqual(found("שמות כ"), "Exodus")
        XCTAssertEqual(found("בראשית א ה"), "Genesis")
        XCTAssertEqual(found("בראשית כג:ד"), "Genesis")
        XCTAssertEqual(found("ברכות ב."), "Berakhot")
        XCTAssertEqual(found("Exodus 20:3"), "Exodus")
        XCTAssertEqual(found("Berakhot 2a"), "Berakhot")
        XCTAssertEqual(found("שמואל א ג"), "I Samuel")
        // "פרק" on the way, letter by letter, keeps the book.
        for text in ["שמות פ", "שמות פר", "שמות פרק", "שמות פרק כ"] { XCTAssertEqual(found(text), "Exodus", text) }
        // Exodus Rabbah is not in this catalogue, and Exodus is not what was typed.
        XCTAssertNil(found("שמות רבה ב"))
        XCTAssertNil(found("שמואל א"), "a book's name alone")
        XCTAssertNil(found("שמות"))
        XCTAssertNil(found("אהבת חסד ג"), "two books of one name")
        XCTAssertNil(found("קשקש ג"))
    }

    // MARK: Endings

    func testNoAnswerOffersARetryAndNotFoundDoesNot() {
        var progress = waiting(exodus, .seconds(1))
        progress.finish(.couldNotCheck(retrying: false))
        XCTAssertTrue(progress.offersRetry)
        XCTAssertFalse(progress.opensPlace)
        progress.begin()
        XCTAssertFalse(progress.offersRetry, "it is already asking again")
        progress.finish(.notFound)
        XCTAssertFalse(progress.offersRetry)
        XCTAssertFalse(progress.opensPlace)
    }

    func testTheNameAndFirstWordsThatLoadLater() {
        var place = answer(exodus)
        place.title = "שמות כ ב"
        let named = place.with((name: "שמות כ׳:ב׳", opening: "אנכי"))
        XCTAssertEqual(named.title, "שמות כ׳:ב׳")
        XCTAssertEqual(named.opening, "אנכי")
        XCTAssertEqual(named.with((name: "אחר", opening: nil)), named, "a full name is not swapped for another")
    }

    // MARK: Steps and movement

    func testTheShelvesGiveWayBeforeTheNameOfTheBook() {
        func choices(_ title: String, _ path: [String]) -> [[String]] {
            LibraryPlaceBook(workKey: "x", title: title, path: path).stepChoices
        }
        // At most two shelves; the middle one gives way first, then the first one.
        XCTAssertEqual(choices("ספר", ["א", "ב", "ג", "ד"]), [["א", "ב", "ספר"], ["א", "…", "ספר"], ["…", "ספר"], ["ספר"]])
        XCTAssertEqual(choices("ספר", ["א"]), [["א", "ספר"], ["…", "ספר"], ["ספר"]])
        XCTAssertEqual(choices("ספר", []), [["ספר"]])
        // A shelf that only repeats the start of the name goes before any other.
        let repentance = "משנה תורה, הלכות תשובה"
        XCTAssertEqual(choices(repentance, ["הלכה", "משנה תורה"]),
                       [["הלכה", "משנה תורה", repentance], ["הלכה", repentance], ["…", repentance], [repentance]])
        XCTAssertEqual(choices("Mishneh Torah, Repentance", ["Halakhah", "Mishneh Torah"])[1], ["Halakhah", "Mishneh Torah, Repentance"])
        // The same letters are not the same word.
        XCTAssertEqual(choices("תורהאור", ["הלכה", "תורה"])[1], ["הלכה", "…", "תורהאור"])
    }

    func testThePathIsWrittenStepByStepThenTheLightAndTheRing() throws {
        func motion(_ elapsed: Double) -> LibraryPlacePathMotion { .init(elapsed: elapsed, steps: 3) }
        XCTAssertEqual(motion(0).step(0), 0)
        XCTAssertEqual(motion(0.28).step(0), 1, accuracy: 1e-6)
        XCTAssertEqual(motion(0.22).step(1), 0)
        XCTAssertEqual(motion(0.72).step(2), 1, accuracy: 1e-6)
        XCTAssertEqual(motion(0.1).line(0), 0)
        XCTAssertEqual(motion(0.4).line(0), 1, accuracy: 1e-6)
        XCTAssertEqual(motion(0.7).light, -1)
        XCTAssertEqual(motion(0.75 + 0.55 * 1.2).light, 0, accuracy: 1e-3)
        XCTAssertNil(motion(1.3).ring)
        let ring = try XCTUnwrap(motion(1.36).ring)
        XCTAssertGreaterThan(ring.scale, 1)
        XCTAssertEqual(try XCTUnwrap(motion(1.35 + 1.1).ring).opacity, 0, accuracy: 1e-6)
    }

    func testReduceMotionShowsTheWholePathAtRest() {
        let still = LibraryPlacePathMotion.still(steps: 3)
        for index in 0..<3 {
            XCTAssertEqual(still.step(index), 1)
            XCTAssertEqual(still.line(index), 1)
        }
        XCTAssertEqual(still.light, -1)
        XCTAssertNil(still.ring)
    }

    // MARK: The magnifier of the system field

    /// On iOS 27.2 the field has no left view, and its magnifier stood still.
    func testTheMagnifierIsFoundWithoutALeftView() {
        let field = UISearchTextField(frame: .init(x: 0, y: 0, width: 300, height: 42))
        field.leftView = nil
        field.subviews.forEach { $0.removeFromSuperview() }
        let clear = UIButton(type: .system)
        clear.addSubview(UIImageView(image: UIImage(systemName: "xmark")))
        field.addSubview(clear)
        XCTAssertTrue(field.magnifier == nil)
        let icon = UIImageView(image: UIImage(systemName: "magnifyingglass"))
        field.addSubview(icon)
        XCTAssertTrue(field.magnifier === icon)
    }

    // MARK: VoiceOver and height

    func testVoiceOverHearsOneLabelWhileItLooks() {
        XCTAssertEqual(LibraryPlaceRow.spoken(waiting(exodus, .milliseconds(300))), .looking)
        XCTAssertEqual(LibraryPlaceRow.spoken(waiting(exodus, .seconds(6))), .looking)
        XCTAssertEqual(LibraryPlaceRow.spoken(waiting(nil, .seconds(1))), .looking)
        var found = waiting(exodus, .seconds(1))
        found.finish(.place(answer(exodus)))
        XCTAssertEqual(LibraryPlaceRow.spoken(found), .place("Exodus20"))
    }

    func testTheRowHasOneHeightInEveryState() {
        func ended(_ screen: LibraryPlaceProgress.Screen) -> LibraryPlaceProgress {
            var progress = LibraryPlaceProgress()
            progress.finish(screen)
            return progress
        }
        var full = answer(exodus)
        full.opening = "וַיְדַבֵּ֣ר אֱלֹהִ֔ים אֵ֛ת כׇּל־הַדְּבָרִ֥ים הָאֵ֖לֶּה לֵאמֹֽר"
        let long = LibraryPlaceBook(workKey: "l", title: String(repeating: "שם ארוך ", count: 20), path: ["הלכה", "משנה תורה"])
        let states = [.init(), waiting(exodus, .seconds(1)), waiting(exodus, .seconds(6)), waiting(long, .seconds(1)),
                      waiting(nil, .seconds(1)), ended(.place(answer(exodus))), ended(.place(full)), ended(.place(answer(long))),
                      ended(.notFound), ended(.couldNotCheck(retrying: false)), ended(.couldNotCheck(retrying: true))]
        for size in [DynamicTypeSize.large, .accessibility5] {
            for direction in [LayoutDirection.rightToLeft, .leftToRight] {
                let heights = Set(states.map { state in
                    UIHostingController(rootView: LibraryPlaceRow(progress: state)
                        .environment(\.dynamicTypeSize, size).environment(\.layoutDirection, direction))
                        .sizeThatFits(in: CGSize(width: 340, height: 2000)).height
                })
                XCTAssertEqual(heights.count, 1, "\(size) \(direction): \(heights)")
                if size == .large { XCTAssertEqual(heights.first ?? 0, 76, accuracy: 4) }
            }
        }
    }
}
