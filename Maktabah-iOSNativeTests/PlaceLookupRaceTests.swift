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

    /// "שמות תתק": Sefaria says at once that there is no such chapter, while the resolver beside it fails or
    /// never answers. That is "not found"; "could not check" is kept for a name service that could not be asked.
    @MainActor
    func testNoSuchPlaceIsNotFoundEvenWhenTheResolverCannotAnswer() async {
        for backend in [BackendID.sefaria, .sefariaEmbedded] {
            for silent in [false, true] {
                let resolver: @Sendable (String, BackendID) async -> (locators: [TextLocator], failed: Bool) = { _, _ in
                    if silent { try? await Task.sleep(for: .seconds(6)) }
                    return ([], true)
                }
                let started = ContinuousClock.now
                await withLookups(resolver: resolver, name: { _, _ in ([], false) }) {
                    let absent = await LibraryPassageMatch.places(for: "שמות תתק", backend: backend)
                    XCTAssertTrue(absent.locators.isEmpty)
                    XCTAssertFalse(absent.failed, "\(backend), silent \(silent)")
                }
                XCTAssertLessThan(ContinuousClock.now - started, .seconds(3), "no wait for the resolver")
                await withLookups(resolver: resolver, name: { _, _ in ([], true) }) {
                    let unchecked = await LibraryPassageMatch.places(for: "שמות תתק", backend: backend)
                    XCTAssertTrue(unchecked.failed, "no network: \(backend), silent \(silent)")
                }
            }
        }
    }

    /// "בראשית א ה" was titled "בראשית א׳": the chapter around the verse, not the verse.
    @MainActor
    func testAVerseIsNamedByItsOwnReference() {
        func place(_ ref: String) -> TextLocator { .init(backend: .sefaria, workKey: "Genesis", position: .canonicalRef(ref)) }
        let section = LibraryTextSection(
            locator: place("Genesis 1"), displayRef: "Genesis 1", heRef: "בראשית א׳",
            segments: [.init(locator: place("Genesis 1:4"), heRef: "בראשית א׳:ד׳", primaryText: "", translation: nil),
                       .init(locator: place("Genesis 1:5"), heRef: "בראשית א׳:ה׳", primaryText: "", translation: nil)],
            previous: nil, next: nil, versions: [], links: [], origin: .remote)
        let hebrew = LibraryPresentationPolicy.prefersHebrew()
        XCTAssertEqual(LibraryPassageMatch.placeName(of: place("Genesis 1:5"), in: section), hebrew ? "בראשית א׳:ה׳" : "Genesis 1:5")
        XCTAssertEqual(LibraryPassageMatch.placeName(of: place("Genesis 1"), in: section), hebrew ? "בראשית א׳" : "Genesis 1")
        XCTAssertNil(LibraryPassageMatch.placeName(of: place("Genesis 1:4-5"), in: section), "a range keeps the typed text")
    }

    // MARK: The library on the device answers first

    private func withLookups(resolver: @escaping @Sendable (String, BackendID) async -> (locators: [TextLocator], failed: Bool),
                             name: @escaping @Sendable (String, BackendID) async -> (locators: [TextLocator], failed: Bool),
                             grace: Duration = .milliseconds(300),
                             _ body: () async -> Void) async {
        let saved = (LibraryPassageMatch.resolverLookup, LibraryPassageMatch.nameLookup, LibraryPassageMatch.localGrace)
        LibraryPassageMatch.resolverLookup = resolver
        LibraryPassageMatch.nameLookup = name
        LibraryPassageMatch.localGrace = grace
        await body()
        (LibraryPassageMatch.resolverLookup, LibraryPassageMatch.nameLookup, LibraryPassageMatch.localGrace) = saved
    }

    private var berakhot2a: TextLocator {
        TextLocator(backend: .sefariaEmbedded, workKey: "Berakhot", position: .canonicalRef("Berakhot 2a"))
    }

    func testAQuickLocalAnswerSendsNothingOnline() async {
        let calls = Calls(), place = berakhot2a
        await withLookups(resolver: { _, _ in ([place], false) }, name: { _, _ in calls.add(); return ([], false) }) {
            let found = await LibraryPassageMatch.places(for: "ברכות ב", backend: .sefariaEmbedded)
            XCTAssertEqual(found.locators, [place])
        }
        XCTAssertEqual(calls.value, 0, "the typed text must not leave the device")
    }

    func testASlowLocalLookupAsksTheNameServiceAfterTheGrace() async {
        let calls = Calls(), online = TextLocator(backend: .sefariaEmbedded, workKey: "Exodus", position: .canonicalRef("Exodus 20"))
        await withLookups(resolver: { _, _ in try? await Task.sleep(for: .seconds(5)); return ([], false) },
                          name: { _, _ in calls.add(); return ([online], false) }) {
            let started = ContinuousClock.now
            let found = await LibraryPassageMatch.places(for: "שמות כ", backend: .sefariaEmbedded)
            XCTAssertEqual(found.locators, [online])
            XCTAssertLessThan(ContinuousClock.now - started, .seconds(2))
        }
        XCTAssertEqual(calls.value, 1)
    }

    func testOfflineTheLocalAnswerStillComes() async {
        let place = berakhot2a
        await withLookups(resolver: { _, _ in try? await Task.sleep(for: .milliseconds(600)); return ([place], false) },
                          name: { _, _ in ([], true) }) {
            let found = await LibraryPassageMatch.places(for: "ברכות ב", backend: .sefariaEmbedded)
            XCTAssertEqual(found.locators, [place])
        }
    }

    func testTheOnlineLibraryStillRacesBoth() async {
        let calls = Calls(), place = exodus20
        await withLookups(resolver: { _, _ in try? await Task.sleep(for: .seconds(5)); return ([], false) },
                          name: { _, _ in calls.add(); return ([place], false) }) {
            let started = ContinuousClock.now
            let found = await LibraryPassageMatch.places(for: "שמות כ", backend: .sefaria)
            XCTAssertEqual(found.locators, [place])
            XCTAssertLessThan(ContinuousClock.now - started, .seconds(1))
        }
        XCTAssertEqual(calls.value, 1)
    }
}

private final class Calls: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func add() { lock.withLock { count += 1 } }
    var value: Int { lock.withLock { count } }
}
