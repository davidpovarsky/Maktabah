import XCTest
@testable import Maktabah

/// On a clean install the library's own resolver can take half a minute or report itself unavailable, while
/// Sefaria's name lookup answers at once. "שמות כ" must then give Exodus 20, not "could not check".
final class PlaceLookupRaceTests: XCTestCase {
    private let exodus20 = TextLocator(backend: .sefaria, workKey: "Exodus", position: .canonicalRef("Exodus 20"))

    func testTheFirstLookupThatFindsThePlaceAnswersAtOnce() async {
        let place = exodus20
        let started = ContinuousClock.now
        let found = await LibraryPassageMatch.firstPlaces([
            { await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }; return ([], false) },  // never ready
            { (locators: [place], failed: false) },
        ], limit: .seconds(8))
        XCTAssertEqual(found.locators, [place])
        XCTAssertFalse(found.failed)
        XCTAssertLessThan(ContinuousClock.now - started, .seconds(2))
    }

    func testAnUnavailableResolverDoesNotHideThePlace() async {
        let place = exodus20
        let found = await LibraryPassageMatch.firstPlaces([
            { (locators: [], failed: true) },  // "backend_unavailable"
            { try? await Task.sleep(for: .milliseconds(200)); return (locators: [place], failed: false) },
        ], limit: .seconds(8))
        XCTAssertEqual(found.locators, [place])
    }

    func testNoPlaceIsAnAbsenceAndNoAnswerIsCouldNotCheck() async {
        let absent = await LibraryPassageMatch.firstPlaces([{ ([], false) }, { ([], false) }], limit: .seconds(8))
        XCTAssertTrue(absent.locators.isEmpty)
        XCTAssertFalse(absent.failed, "both said there is no such place")
        let silent = await LibraryPassageMatch.firstPlaces([
            { await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }; return ([], false) },
        ], limit: .milliseconds(300))
        XCTAssertTrue(silent.failed, "no answer within the limit is could not check")
    }
}
