import UIKit
import XCTest
import Observation
@testable import Maayanot

/// Guards for the deliberate fixes in docs/FORK_DECISIONS.md. Each test names the
/// entry it guards; undoing that fix should make the test fail.

// MARK: - The editor column only when a docked editor exists

@MainActor
final class AnnotationEditorSidebarColumnGuardTests: XCTestCase {
    func testNoColumnWithoutAnEditorThatOpensInIt() {
        XCTAssertFalse(AnnotationEditorSidebarColumnPolicy.isNeeded { _ in nil })
        XCTAssertFalse(AnnotationEditorSidebarColumnPolicy.isNeeded { _ in [.window, .fullScreen] })
    }

    func testColumnWhenOneEditorOpensInIt() {
        XCTAssertTrue(AnnotationEditorSidebarColumnPolicy.isNeeded { $0 == .notebook ? [.sidebar] : nil })
        XCTAssertTrue(AnnotationEditorSidebarColumnPolicy.isNeeded { $0 == .pinkha ? Set(AnnotationEditorPresentationMode.allCases) : [.window] })
    }
}

// MARK: - A replaced Sefaria session is followed; a real failure still times out

@MainActor
final class SefariaSessionEpochGuardTests: XCTestCase {
    func testWaitingOnAReplacedSessionEndsAtOnce() async throws {
        // Read-only against the live runtime the test host always has: waiting on an
        // epoch older than the current one is exactly a replaced session. Only a
        // bridge that never had a session is given one first.
        let bridge = SefariaJSRPCBridge.shared
        var current = await bridge.sessionEpoch
        if current == 0 {
            if await bridge.hasTransport { throw XCTSkip("A transport is attached at epoch 0.") }
            current = await bridge.bumpSessionEpoch()
        }
        let start = Date()
        do {
            try await bridge.waitForReady(timeoutSeconds: 5, expectedGeneration: current - 1)
            XCTFail("waitForReady returned for a session that had been replaced")
        } catch let error as SefariaRPCError {
            XCTAssertEqual(error.code, "SESSION_REPLACED")
        }
        // Without the fix the wait runs to its 5 s deadline and ends in READY_TIMEOUT.
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
    }

    func testARuntimeThatNeverBecomesReadyStillTimesOut() async throws {
        // Needs a runtime that is not ready. The test host always has a live one, and
        // the bridge is a single shared instance, so in the test host this skips; it
        // runs only where no Sefaria runtime is attached (see docs/FORK_DECISIONS.md).
        let bridge = SefariaJSRPCBridge.shared
        if await bridge.hasTransport {
            throw XCTSkip("Skipped: a live Sefaria runtime is attached, and the bridge is shared; nothing here can be not ready.")
        }
        let current = await bridge.sessionEpoch
        do {
            try await bridge.waitForReady(timeoutSeconds: 0.5, expectedGeneration: current)
            XCTFail("waitForReady returned without a ready runtime")
        } catch let error as SefariaRPCError {
            XCTAssertEqual(error.code, "READY_TIMEOUT")
        }
    }
}

// MARK: - Reading logs: Caches, capped, and the one-time cleanup of the old ones

@MainActor
final class ReadingLogGuardTests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("fork-log-guard-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        suite = "fork-log-guard-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    private func write(_ name: String, in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("x\n".utf8).write(to: folder.appendingPathComponent(name))
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    func testCleanupRemovesOnlyTheTwoOldLogs() throws {
        let folder = root.appendingPathComponent("OtzariaLogs")
        try write("otzaria-reader.log", in: folder)
        try write("otzaria-index.log", in: folder)
        try write("notes.txt", in: folder)
        try write("keep.txt", in: root)

        OtzariaLegacyLogCleanup.runOnce(defaults: defaults, documents: root)

        XCTAssertFalse(exists(folder.appendingPathComponent("otzaria-reader.log")))
        XCTAssertFalse(exists(folder.appendingPathComponent("otzaria-index.log")))
        XCTAssertTrue(exists(folder.appendingPathComponent("notes.txt")), "another file in the folder was removed")
        XCTAssertTrue(exists(root.appendingPathComponent("keep.txt")), "a file outside the folder was removed")
        XCTAssertTrue(defaults.bool(forKey: OtzariaLegacyLogCleanup.completedKey))
    }

    func testCleanupRemovesTheEmptiedFolderAndRunsOnce() throws {
        let folder = root.appendingPathComponent("OtzariaLogs")
        try write("otzaria-reader.log", in: folder)
        OtzariaLegacyLogCleanup.runOnce(defaults: defaults, documents: root)
        XCTAssertFalse(exists(folder))

        try write("otzaria-reader.log", in: folder)
        OtzariaLegacyLogCleanup.runOnce(defaults: defaults, documents: root)
        XCTAssertTrue(exists(folder.appendingPathComponent("otzaria-reader.log")), "the cleanup ran a second time")
    }

    /// Meant for the Release test build (testability on). A DEBUG app keeps the
    /// trace on purpose, so there the test skips and says so.
    func testReleaseBuildWritesNoReaderTrace() throws {
        guard !OtzariaFileLogger.isEnabled else {
            throw XCTSkip("Skipped: this app was compiled with DEBUG, which keeps the reader trace on purpose. "
                          + "This check only means something in the Release test build.")
        }
        let manager = FileManager.default
        let places = [FileManager.SearchPathDirectory.cachesDirectory, .documentDirectory].compactMap {
            manager.urls(for: $0, in: .userDomainMask).first?
                .appendingPathComponent("OtzariaLogs/otzaria-reader.log")
        }
        let before = places.map { try? Data(contentsOf: $0) }
        let marker = "fork-guard-\(UUID().uuidString)"
        var built = false
        func message() -> String { built = true; return marker }

        OtzariaFileLogger.shared.log(message())
        Thread.sleep(forTimeInterval: 1) // a queued write would have landed by now

        XCTAssertFalse(built, "a release build must not even build the trace message")
        XCTAssertEqual(places.map { try? Data(contentsOf: $0) }, before, "a release build wrote to the reader trace")
        for place in places {
            if let data = try? Data(contentsOf: place) {
                XCTAssertFalse(String(decoding: data, as: UTF8.self).contains(marker))
            }
        }
    }

    func testLogsLiveInCachesAndStayUnderTheirLimit() throws {
        let file = OtzariaLogFile(name: "fork-guard-\(UUID().uuidString).log", maximumBytes: 1024)
        defer { file.clear() }
        let path = try XCTUnwrap(file.url).path
        XCTAssertTrue(path.contains("/Library/Caches/"), path)
        XCTAssertFalse(path.contains("/Documents/"), path)

        for index in 0..<100 { file.append("line \(index) " + String(repeating: "x", count: 40)) }
        let text = file.readText()
        XCTAssertFalse(text.isEmpty)
        XCTAssertLessThanOrEqual(text.utf8.count, 1024)
        XCTAssertTrue(text.contains("line 99 "), "the newest line must be kept")
    }
}

// MARK: - Exact-place lookup

@MainActor
final class PassageLookupGuardTests: XCTestCase {
    func testOnlineResolverLimitIsEightSeconds() {
        XCTAssertEqual(LibraryPassageMatch.onlineLimit, .seconds(8))
    }

    func testTimeLimitEndsASlowLookupAndKeepsAQuickOne() async {
        let start = ContinuousClock.now
        let slow: Int? = await LibraryPassageMatch.withTimeLimit(.milliseconds(100)) {
            try? await Task.sleep(for: .seconds(5))
            return 1
        }
        XCTAssertNil(slow)
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))

        let quick: Int? = await LibraryPassageMatch.withTimeLimit(.seconds(5)) { 7 }
        XCTAssertEqual(quick, 7)
    }

    func testCouldNotCheckIsNotNotFound() {
        // Timed out, or failed with nothing found: could not check.
        XCTAssertTrue(LibraryPassageMatch.onlineLookupFailed(nil))
        XCTAssertTrue(LibraryPassageMatch.onlineLookupFailed((locators: [], failed: true)))
        // The resolver answered, even with nothing: a real "not found".
        XCTAssertFalse(LibraryPassageMatch.onlineLookupFailed((locators: [], failed: false)))
        let place = TextLocator(backend: .sefaria, workKey: "Exodus", position: .canonicalRef("Exodus 23:4"))
        XCTAssertFalse(LibraryPassageMatch.onlineLookupFailed((locators: [place], failed: true)))

        XCTAssertTrue(LibraryPassageMatch.Outcome(matches: [], lookupFailed: true).couldNotCheck)
        XCTAssertFalse(LibraryPassageMatch.Outcome(matches: [], lookupFailed: false).couldNotCheck)
    }

    func testHebrewNumeralsAndAddresses() {
        XCTAssertEqual(EmbeddedHebrewReference.number("כג"), 23)
        XCTAssertEqual(EmbeddedHebrewReference.number("טו"), 15)
        XCTAssertEqual(EmbeddedHebrewReference.number("תשפו"), 786)
        XCTAssertNil(EmbeddedHebrewReference.number("x"))

        XCTAssertEqual(EmbeddedHebrewReference.address("כג:ד"), "23:4")
        XCTAssertEqual(EmbeddedHebrewReference.address("כג ד"), "23:4")
        XCTAssertEqual(EmbeddedHebrewReference.address("ט״ו:ג׳"), "15:3")
        XCTAssertEqual(EmbeddedHebrewReference.address("ב."), "2a")
        XCTAssertEqual(EmbeddedHebrewReference.address("ב:"), "2b")
        XCTAssertNil(EmbeddedHebrewReference.address("23:4"))
    }

    func testEmbeddedDafAndSegmentKeepTheirAddress() {
        let work = LibraryWork(locator: .init(backend: .sefariaEmbedded, workKey: "Berakhot", position: .canonicalRef("Berakhot")),
                               title: "Berakhot", heTitle: "ברכות", categories: ["Talmud"], description: nil)
        for page in ["2a", "12b", "15a", "16b", "101a"] {
            let title = TalmudHebrewAddressFormatter.format(address: page)
            XCTAssertEqual(EmbeddedHebrewReference.english("ברכות " + title, works: [work]), "Berakhot " + page)
            XCTAssertEqual(EmbeddedHebrewReference.english("ברכות " + title + ":ג׳", works: [work]), "Berakhot " + page + ":3")
        }
        XCTAssertEqual(EmbeddedHebrewReference.english("ברכות דף י״ב ע\"ב", works: [work]), "Berakhot 12b")
        XCTAssertEqual(EmbeddedHebrewReference.address("ב. ג"), "2a:3")
        XCTAssertNil(EmbeddedHebrewReference.address("ב.:"))
        XCTAssertEqual(EmbeddedHebrewReference.address("א:ע״ב"), "1:72")
    }

    func testOnlyAnUnambiguousHebrewTitleCanSelectAWork() {
        func book(_ key: String, _ title: String) -> LibraryWork {
            .init(locator: .init(backend: .sefariaEmbedded, workKey: key, position: .canonicalRef(key)),
                  title: key, heTitle: title, categories: [], description: nil)
        }
        let first = book("One", "ספר"), second = book("Two", "ספר")
        let longer = book("Three", "ספר אחר")
        for works in [[first, second, longer], [longer, second, first]] {
            XCTAssertNil(EmbeddedHebrewReference.english("ספר א", works: works))
            XCTAssertEqual(EmbeddedHebrewReference.english("ספר אחר ב:ג", works: works), "Three 2:3")
        }
        XCTAssertEqual(EmbeddedHebrewReference.english("ספר א", works: [first, first]), "One 1")
    }

    func testChapterAndSectionNumbersKeepTheirMeaningOutsideTalmud() {
        for (key, title) in [("Mishnah Berakhot", "משנה ברכות"), ("Mishneh Torah, Repentance", "משנה תורה, הלכות תשובה"),
                             ("Shulchan Arukh, Orach Chayim", "שולחן ערוך, אורח חיים")] {
            let work = LibraryWork(locator: .init(backend: .sefariaEmbedded, workKey: key, position: .canonicalRef(key)),
                                   title: key, heTitle: title, categories: [], description: nil)
            XCTAssertEqual(EmbeddedHebrewReference.english(title + " ב׳:ג׳", works: [work]), key + " 2:3")
            XCTAssertEqual(EmbeddedHebrewReference.english(title + " א ע״ב", works: [work]), key + " 1:72")
        }
    }

    func testHebrewTitleAndAddressReadLocally() {
        let exodus = LibraryWork(locator: TextLocator(backend: .sefariaEmbedded, workKey: "Exodus", position: .canonicalRef("Exodus")),
                                 title: "Exodus", heTitle: "שמות", categories: ["Tanakh"], description: nil)
        let berakhot = LibraryWork(locator: TextLocator(backend: .sefariaEmbedded, workKey: "Berakhot", position: .canonicalRef("Berakhot")),
                                   title: "Berakhot", heTitle: "ברכות", categories: ["Talmud"], description: nil)
        XCTAssertEqual(EmbeddedHebrewReference.english("שמות כג:ד", works: [exodus, berakhot]), "Exodus 23:4")
        XCTAssertEqual(EmbeddedHebrewReference.english("ברכות ב.", works: [exodus, berakhot]), "Berakhot 2a")
        XCTAssertNil(EmbeddedHebrewReference.english("Exodus 23:4", works: [exodus, berakhot]))
    }
}

// MARK: - Book names from the loaded catalogue

@MainActor
final class CatalogueTitleGuardTests: XCTestCase {
    func testShownNameComesFromTheCatalogueByBackendAndWork() {
        let hebrew = BooksData(id: -7, title: "שמות",
                               backendLocator: TextLocator(backend: .sefariaEmbedded, workKey: "Exodus", position: .canonicalRef("Exodus")))
        let unnamed = BooksData(id: -8, title: "",
                                backendLocator: TextLocator(backend: .sefariaEmbedded, workKey: "Genesis", position: .canonicalRef("Genesis")))
        let legacy = BooksData(id: 12, title: "Legacy book")
        let index = LibraryCatalogStore.currentTitleIndex([hebrew, unnamed, legacy])

        XCTAssertEqual(index[LibraryCatalogStore.currentTitleKey(workKey: "Exodus", backend: .sefariaEmbedded)], "שמות")
        // Notes saved with the online Sefaria library use the same work keys.
        XCTAssertEqual(index[LibraryCatalogStore.currentTitleKey(workKey: "Exodus", backend: .sefaria)], "שמות")
        XCTAssertNil(index[LibraryCatalogStore.currentTitleKey(workKey: "Exodus", backend: .otzaria)],
                     "a name from one library must not name another library's work")
        XCTAssertNil(index[LibraryCatalogStore.currentTitleKey(workKey: "Genesis", backend: .sefariaEmbedded)])
        XCTAssertEqual(index.count, 1)
    }
}

/// Names a test catalogue knows, and how often a drawn title was told to redraw.
private final class TitleProbe: @unchecked Sendable {
    var names: [String: String] = [:]
    var changes = 0
}

@MainActor
final class CatalogueTitleRedrawGuardTests: XCTestCase {
    func testShownTitleIsStoredBeforeTheLoadAndCurrentAfterItWithOneChange() {
        let center = NotificationCenter()
        let probe = TitleProbe()
        let titles = LibraryCatalogTitles(center: center) { key, _ in probe.names[key] }
        let book = BooksData(id: -7, title: "בראשית",
                             backendLocator: TextLocator(backend: .sefariaEmbedded, workKey: "Genesis", position: .canonicalRef("Genesis")))

        // As a view draws it: the title, watched for changes.
        withObservationTracking { _ = titles.title(for: book) } onChange: { probe.changes += 1 }
        XCTAssertEqual(titles.title(for: book), "בראשית", "before the load: the stored title")

        probe.names["Genesis"] = "Genesis" // the catalogue arrives, in English
        XCTAssertEqual(probe.changes, 0, "nothing redraws until the load is announced")

        center.post(name: .libraryCatalogDidLoad, object: nil)
        XCTAssertEqual(probe.changes, 1, "one redraw for the load")
        XCTAssertEqual(titles.revision, 1)
        XCTAssertEqual(titles.title(for: book), "Genesis", "after the load: the catalogue's name")
    }
}

// MARK: - English translations read left to right

@MainActor
final class TranslationDirectionGuardTests: XCTestCase {
    private func direction(of text: String) throws -> NSWritingDirection {
        let result = ArabicTextRenderer().render(text: text, showHarakat: true)
        let style = try XCTUnwrap(result.attributedString.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        return style.baseWritingDirection
    }

    func testFirstStrongLetterDecides() {
        XCTAssertFalse(ArabicTextRenderer.startsRightToLeft("In the beginning"))
        XCTAssertFalse(ArabicTextRenderer.startsRightToLeft("1. (a) In the beginning"))
        XCTAssertTrue(ArabicTextRenderer.startsRightToLeft("בראשית ברא"))
        XCTAssertTrue(ArabicTextRenderer.startsRightToLeft("(א) בראשית"))
        XCTAssertTrue(ArabicTextRenderer.startsRightToLeft("بسم الله"))
    }

    func testEnglishTextIsLaidOutLeftToRight() throws {
        XCTAssertEqual(try direction(of: "In the beginning God created the heaven and the earth."), .leftToRight)
        XCTAssertEqual(try direction(of: "בראשית ברא אלהים את השמים ואת הארץ"), .rightToLeft)
    }
}

// MARK: - Original row order in Hebrew

@MainActor
final class ListRowOrderGuardTests: XCTestCase {
    private var window: UIWindow?

    override func tearDown() {
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    /// Lays the row out in a real window of the test host. Off-window, the row's
    /// stack did not see the forced direction (the first run measured Hebrew
    /// left to right), so the test measured nothing real.
    private func frames(direction: UITraitEnvironmentLayoutDirection) throws -> (chevron: CGRect, name: CGRect, width: CGFloat) {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
                                  "the test host has no window scene")
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 360, height: 200)
        window.traitOverrides.layoutDirection = direction
        let host = UIViewController()
        host.view.semanticContentAttribute = direction == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
        window.rootViewController = host
        window.isHidden = false
        self.window = window
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 360, height: 60))
        container.semanticContentAttribute = direction == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
        host.view.addSubview(container)
        var configuration = ListContentConfiguration(root: true)
        configuration.text = "בראשית"
        configuration.leadingAccessory = .icon("book")
        let row = ListContentView(configuration)
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            row.topAnchor.constraint(equalTo: container.topAnchor),
        ])
        window.layoutIfNeeded()
        container.layoutIfNeeded()
        XCTAssertEqual(row.effectiveUserInterfaceLayoutDirection, direction == .rightToLeft ? .rightToLeft : .leftToRight,
                       "the row must actually be laid out in the direction under test")

        func label(in view: UIView) -> UILabel? {
            if let label = view as? UILabel, label.text == "בראשית" { return label }
            return view.subviews.lazy.compactMap(label(in:)).first
        }
        let name = try XCTUnwrap(label(in: row))
        XCTAssertFalse(row.chevronIcon.isHidden)
        return (row.chevronIcon.convert(row.chevronIcon.bounds, to: container),
                name.convert(name.bounds, to: container), container.bounds.width)
    }

    func testArrowLeadsFromTheRightInHebrew() throws {
        let layout = try frames(direction: .rightToLeft)
        XCTAssertGreaterThan(layout.chevron.midX, layout.name.midX, "the arrow must be on the reading side of the name")
        XCTAssertGreaterThan(layout.chevron.midX, layout.width / 2)
    }

    func testArrowLeadsFromTheLeftInEnglish() throws {
        let layout = try frames(direction: .leftToRight)
        XCTAssertLessThan(layout.chevron.midX, layout.name.midX)
        XCTAssertLessThan(layout.chevron.midX, layout.width / 2)
    }
}
