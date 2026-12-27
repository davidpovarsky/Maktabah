import Foundation
import XCTest
@testable import Maayanot

final class MishnahEditionTests: XCTestCase {
    private let key = "Mishnah Berakhot"
    private let old = LibraryTextVersionSelection(title: "Earlier source", language: "he")

    private func fixture(origin: LibraryTextSection.Origin = .diskCache) throws -> SefariaSection {
        let json = #"""
        [{"versionTitle":"Earlier source","language":"he","license":"Copyright","isSource":true,
          "text":["אחד",null,"שלושה"]},
         {"versionTitle":"English","language":"en","actualLanguage":"en","isSource":false,
          "versionTitleInHebrew":"תרגום","versionSource":"https://example.org/edition",
          "versionNotes":"Synthetic","license":"CC-BY 4.0","text":["First",null,"Third"]}]
        """#
        let versions = try JSONDecoder().decode([SefariaVersion].self, from: Data(json.utf8))
        return .init(ref: key + " 1", heRef: "משנה ברכות א׳", sectionRef: key + " 1", indexTitle: key,
                     next: key + " 2", prev: nil, versions: versions, linksBySegment: [], origin: origin)
    }

    func testBundledCatalogueAndAddresses() throws {
        XCTAssertEqual(MishnahEditionPolicy.works.count, 63)
        XCTAssertEqual(MishnahEditionPolicy.preferred(for: "Pirkei Avot")?.language, "he")
        for key in ["Berakhot", "Bartenura on Mishnah Berakhot", "Mishnah Torah", "Mishnah Berakhot 1:2",
                    "Mishnat Eretz Yisrael on Mishnah Berakhot", "Jerusalem Talmud Berakhot"] {
            XCTAssertNil(MishnahEditionPolicy.preferred(for: key))
        }
        var chapters = 0, lines = 0
        for work in MishnahEditionPolicy.works {
            var next: TextLocator? = .init(backend: .sefaria, workKey: work, position: .canonicalRef(work))
            var chapter = 0
            while let at = next, chapter <= 30 {
                chapter += 1
                let page = try XCTUnwrap(MishnahEditionPolicy.bundledSection(at: at))
                XCTAssertEqual(page.locator.position, .canonicalRef("\(work) \(chapter)"))
                XCTAssertEqual(page.versions.first?.credit.license, .publicDomain)
                XCTAssertEqual(page.versions.first?.title, "Mishnah, ed. Romm, Vilna 1913")
                XCTAssertEqual(page.versions.first?.sourceURL?.host, "www.nli.org.il")
                XCTAssertFalse(page.segments.isEmpty)
                for (i, row) in page.segments.enumerated() {
                    XCTAssertEqual(row.locator.position, .canonicalRef("\(work) \(chapter):\(i + 1)"))
                    XCTAssertFalse(row.primaryText.isEmpty)
                    lines += 1
                }
                next = page.next
                chapters += 1
            }
            XCTAssertNil(next)
        }
        XCTAssertEqual(chapters, 523)
        XCTAssertEqual(lines, 4176)
    }

    func testActualEditionAndTranslationSurviveOldCachesAndPackages() throws {
        for origin in [LibraryTextSection.Origin.remote, .diskCache, .offline] {
            let data = try fixture(origin: origin)
            let explicit = data.asLibrarySection(selected: old)
            let page = data.asLibrarySection()
            XCTAssertEqual(page.locator, explicit.locator)
            XCTAssertEqual(page.next, explicit.next)
            XCTAssertEqual(page.segments.prefix(3).map(\.locator), explicit.segments.map(\.locator))
            XCTAssertNotEqual(page.segments.first?.primaryText, explicit.segments.first?.primaryText)
            XCTAssertEqual(page.segments[2].translation, "Third")
            XCTAssertNil(page.segments[1].translation)
            XCTAssertEqual(explicit.segments[1].primaryText, "")
            XCTAssertEqual(page.credits(mode: .both).map(\.license), [.publicDomain, .ccBY])
            XCTAssertEqual(page.credits(mode: .translation).first?.heTitle, "תרגום")
            XCTAssertEqual(page.credits(mode: .translation).first?.notes, "Synthetic")
            let locator = page.segments[0].locator
            let rendered = LibraryReaderRenderModel(section: page, preferredMode: .both)
            XCTAssertEqual(page.displayedTextVersion(for: locator, in: rendered)?.title, MishnahEditionPolicy.edition.title)
            let translated = LibraryReaderRenderModel(section: page, preferredMode: .translation)
            XCTAssertNil(page.displayedTextVersion(for: locator, in: translated))
            let original = LibraryReaderRenderModel(section: explicit, preferredMode: .source)
            XCTAssertEqual(explicit.displayedTextVersion(for: locator, in: original)?.title, old.title)
            XCTAssertEqual(explicit.displayedTextVersion(for: locator, in: original)?.credit.license, .copyright)
            XCTAssertNil(page.displayedTextVersion(for: locator, in: original))
        }
    }

    func testNothingIsBorrowedForMissingBikkurimChapter() throws {
        let work = "Mishnah Bikkurim"
        let ref = work + " 4"
        let versions = try fixture().versions
        func page(_ origin: LibraryTextSection.Origin) -> LibraryTextSection {
            SefariaSection(ref: ref, heRef: nil, sectionRef: ref, indexTitle: work, next: nil, prev: nil,
                           versions: versions, linksBySegment: [], origin: origin).asLibrarySection()
        }
        let online = page(.remote)
        XCTAssertNil(MishnahEditionPolicy.bundledSection(at: online.locator))
        XCTAssertEqual(online.segments.first?.primaryText, "אחד")
        XCTAssertEqual(online.credits(mode: .both).map(\.role), [.source, .translation])
        let downloaded = page(.offline)
        XCTAssertEqual(downloaded.credits(mode: .source).first?.title, old.title)
        XCTAssertEqual(downloaded.credits(mode: .source).first?.license, .copyright)
    }

    func testSearchEditionIsEvidenceForAuditedWorks() throws {
        for title in ["Kehati Mishna; Jerusalem, 2016", "Torat Emet 357"] {
            for backend in [BackendID.sefaria, .sefariaEmbedded] {
                let hit = LibraryTextVersionIntent(searchBackend: backend, title: title, language: "he", workKey: key)
                XCTAssertEqual(hit, .providerDefault)
                XCTAssertNil(hit.resolved(preserving: old))
            }
            let exact = LibraryTextVersionSelection(title: title, language: "he")
            XCTAssertEqual(LibraryTextVersionIntent(selection: exact), .exact(exact))
            XCTAssertEqual(LibraryTextVersionIntent(searchBackend: .sefaria, title: title, language: "he",
                                                   workKey: "Bartenura on " + key), .providerDefault)
            XCTAssertEqual(LibraryTextVersionIntent(searchBackend: .sefaria, title: title, language: "he",
                                                   workKey: "Other Work"), .exact(exact))
        }
        let locator = try fixture().asLibrarySection().segments[2].locator
        let destination = ReaderDestinationResolver.resolve(locator: locator)
        XCTAssertEqual(destination.focusLocator, locator)
        let chapter = try XCTUnwrap(MishnahEditionPolicy.bundledSection(at: destination.sectionLocator))
        XCTAssertEqual(chapter.segments[2].locator, locator)
    }

    func testOtzariaRequiresTheBookAndOneWholeAddress() throws {
        let title = "משנה ברכות"
        for ref in ["משנה ברכות, א, ג", "משנה ברכות א׳:ג׳", "משנה ברכות פרק א משנה ג", "משנה ברכות 1:3"] {
            let row = try XCTUnwrap(MishnahEditionPolicy.otzariaLine(title: title, heRef: ref, original: "גוף"))
            XCTAssertEqual(row.credit.license, .publicDomain)
            XCTAssertEqual(row.text, try fixture().asLibrarySection().segments[2].primaryText)
            XCTAssertNil(MishnahEditionPolicy.otzariaLine(title: "ברכות", heRef: ref, original: "דף"))
            XCTAssertNil(MishnahEditionPolicy.otzariaLine(title: "פירוש על " + title, heRef: ref, original: "פירוש"))
            XCTAssertNil(MishnahEditionPolicy.otzariaLine(title: title, heRef: ref, original: "<h2>פרק</h2>"))
        }
        for ref in ["משנה ברכות 23", "משנה ברכות פרק א", "משנה ברכות א:ג-ד", "משנה ברכות א:ו",
                    "משנה ברכות א:ג:א", "משנה ברכות א:ג הערה", "משנה שבת א:ג", "משנה ברכות 0:1", ""] {
            XCTAssertNil(MishnahEditionPolicy.otzariaLine(title: title, heRef: ref, original: "גוף"), ref)
        }
    }

    func testOtzariaSelectionAndCitationUseDisplayedOffsetsAndOriginalLineIDs() throws {
        let title = "משנה ברכות"
        func line(_ index: Int, _ ref: String) -> LibraryTextSegment {
            let replacement = MishnahEditionPolicy.otzariaLine(title: title, heRef: ref, original: "גוף")
            return .init(locator: .init(backend: .otzaria, workKey: "book:34", position: .legacyLine(index)),
                         heRef: ref, primaryText: replacement?.text ?? "כותרת", translation: nil, sourceCredit: replacement?.credit)
        }
        let rows = [line(10, title), line(13, title + ", א, א"), line(17, title + ", א, ב")]
        let page = LibraryTextSection(locator: rows[0].locator, displayRef: title, heRef: title, segments: rows,
                                      previous: nil, next: nil, versions: [], links: [], origin: .offline)
        let model = LibraryReaderRenderModel(section: page, preferredMode: .source)
        let selection = model.renderedSegments[2].visualRange
        XCTAssertEqual(model.renderedSegment(at: selection.location)?.locator, rows[2].locator)
        XCTAssertEqual(model.sourceName(of: selection, hebrew: true), rows[2].heRef)
        XCTAssertEqual((model.text as NSString).substring(with: selection), rows[2].primaryText.readerPlainText)
        XCTAssertEqual(page.credits(mode: .source, otzaria: .otzaria(sourceName: "Sefaria")).map(\.license),
                       [.unknown, .publicDomain])
        XCTAssertNil(page.displayedTextVersion(for: rows[0].locator, in: model))
        XCTAssertEqual(page.displayedTextVersion(for: rows[2].locator, in: model)?.title, MishnahEditionPolicy.edition.title)
    }

    func testCorrectionTitleIsBoundedButCreditRetainsFullTitle() throws {
        let title = String(repeating: "א", count: 220)
        let raw = #"{"versionTitle":"\#(title)","language":"he","isSource":true,"text":["א"]}"#
        let source = try JSONDecoder().decode(SefariaVersion.self, from: Data(raw.utf8))
        let page = SefariaSection(ref: "Genesis 1", heRef: nil, sectionRef: "Genesis 1", indexTitle: "Genesis",
                                  next: nil, prev: nil, versions: [source], linksBySegment: [], origin: .offline).asLibrarySection()
        let model = LibraryReaderRenderModel(section: page, preferredMode: .source)
        let version = try XCTUnwrap(page.displayedTextVersion(for: page.segments[0].locator, in: model))
        XCTAssertEqual(version.title.count, 200)
        XCTAssertEqual(version.credit.title, title)
        XCTAssertEqual(version.credit.license, .unknown)
    }
}

extension MishnahEditionTests {
    func testLinkedCommentaryAndPreviewKeepTheSameAnchors() throws {
        let data = try fixture()
        let before = data.asLibrarySection(selected: old)
        let after = data.asLibrarySection()
        let ref = key + " 1:3"
        let comment = LibraryRelatedSource(
            locator: .init(backend: .sefaria, workKey: "Comment", position: .canonicalRef("Comment 1:3:1")),
            displayRef: "Comment 1:3:1", heRef: nil, category: "Commentary", type: "commentary",
            collectiveTitle: nil, heCollectiveTitle: nil, primaryText: "פירוש", translation: nil,
            versionTitle: nil, heVersionTitle: nil, license: nil, anchorRefs: [ref])
        let oldGraph = LibraryStudyGraphMapper.graph(for: before, sources: [comment])
        let graph = LibraryStudyGraphMapper.graph(for: after, sources: [comment])
        XCTAssertEqual(graph, oldGraph)
        XCTAssertEqual(graph.links.first?.sourceLocators, [before.segments[2].locator])
        let preview = MishnahEditionPolicy.applyingDefault(to: LibraryRelatedSource(
            locator: before.segments[2].locator, displayRef: ref, heRef: nil, category: "Mishnah",
            type: "link", collectiveTitle: nil, heCollectiveTitle: nil, primaryText: "שלושה", translation: "Third",
            versionTitle: old.title, heVersionTitle: nil, license: "Copyright", anchorRefs: ["Comment 1:3:1"]))
        XCTAssertEqual(preview.primaryText, after.segments[2].primaryText)
        XCTAssertEqual(preview.translation, "Third")
        XCTAssertEqual(preview.versionTitle, MishnahEditionPolicy.edition.title)
        XCTAssertEqual(preview.license, "Public Domain")
        XCTAssertEqual(preview.anchorRefs, ["Comment 1:3:1"])
    }
}

extension MishnahEditionTests {
    func testEqualCountsDoNotPermitAvotSix() throws {
        for origin in [LibraryTextSection.Origin.remote, .offline, .diskCache] {
            let data = try fixture()
            let page = SefariaSection(ref: "Pirkei Avot 6", heRef: nil, sectionRef: "Pirkei Avot 6",
                indexTitle: "Pirkei Avot", next: nil, prev: "Pirkei Avot 5", versions: data.versions,
                linksBySegment: [], origin: origin).asLibrarySection()
            XCTAssertEqual(page.credits(mode: .source).first?.title, old.title)
            XCTAssertEqual(page.segments.first?.primaryText, "אחד")
            XCTAssertNil(MishnahEditionPolicy.bundledSection(at: page.locator))
            XCTAssertTrue(DefaultEditionPolicy.choices(for: page.segments[0].locator).isEmpty)
        }
        for title in ["פרקי אבות", "משנה אבות"] {
            XCTAssertNil(MishnahEditionPolicy.otzariaLine(title: title, heRef: title + " ו:ה", original: "גוף"))
        }
        XCTAssertNotNil(MishnahEditionPolicy.otzariaLine(title: "פרקי אבות", heRef: "פרקי אבות ה:ה", original: "גוף"))
        XCTAssertNil(MishnahEditionPolicy.otzariaLine(title: "משנה ביכורים", heRef: "משנה ביכורים ד:א", original: "גוף"))
    }

    func testAuditedScopeIsPerSectionAndRole() {
        func choices(_ key: String, _ address: String, _ backend: BackendID = .sefaria) -> [DefaultEditionPolicy.Entry] {
            DefaultEditionPolicy.choices(for: .init(backend: backend, workKey: key, position: .canonicalRef(key + " " + address)))
        }
        XCTAssertEqual(choices("Berakhot", "2a:3-4").map(\.expectedCount), [14, 14])
        XCTAssertEqual(choices("Berakhot", "12a").map(\.role), [.source])
        XCTAssertTrue(choices("Berakhot", "11a:1").isEmpty)
        XCTAssertTrue(choices("Berakhot", "200a").isEmpty)
        XCTAssertTrue(choices("Berakhot", "2a", .otzaria).isEmpty)
        XCTAssertEqual(choices("Mishnah Shevuot", "1").map(\.role), [.source])
        XCTAssertEqual(choices("Mishneh Torah, Festival Offering", "2").map(\.role), [.source])
        XCTAssertEqual(choices("Mishneh Torah, Festival Offering", "3").map(\.role), [.source, .translation])
        XCTAssertEqual(choices("Onkelos Genesis", "1").first?.selection.title.last, " ")
        XCTAssertEqual(choices("Esther", "1").map(\.role), [.translation])
        XCTAssertTrue(choices("Other Work", "1").isEmpty)
        XCTAssertEqual(SefariaRef.inferredWorkKey(from: "Pesach Haggadah, Barech, Third Cup of Wine 2"), "Pesach Haggadah")
        XCTAssertEqual(SefariaRef.inferredWorkKey(from: "Pesach Haggadah, Other Work 2"), "Pesach Haggadah, Other Work")
    }

    func testPairedPackageAndLinkedSnippetUseOnlyVerifiedRoles() throws {
        func make(_ title: String, _ language: String, _ license: String, _ count: Int) throws -> SefariaVersion {
            let data = try JSONSerialization.data(withJSONObject: [
                "versionTitle": title, "language": language, "license": license, "isSource": language == "he",
                "text": (1...count).map { "\(title) \($0)" }
            ])
            return try JSONDecoder().decode(SefariaVersion.self, from: data)
        }
        let source = "Wikisource Talmud Bavli"
        let english = "Tractate Berakot by A. Cohen, Cambridge University Press, 1921"
        let original = try fixture().versions
        func package(_ key: String = "Berakhot", count: Int = 14, license: String = "CC-BY-SA") throws -> SefariaSection {
            let versions = try original + [make(source, "he", license, count), make(english, "en", "Public Domain", 14)]
            return .init(ref: key + " 2a", heRef: nil, sectionRef: key + " 2a", indexTitle: key, next: nil,
                         prev: nil, versions: versions, linksBySegment: [], origin: .offline)
        }
        let data = try package()
        let page = data.asLibrarySection()
        XCTAssertEqual(page.versions.map(\.title), [source, english])
        XCTAssertTrue(DefaultEditionPolicy.isPreferred(page))
        XCTAssertEqual(data.asLibrarySection(selected: old).versions.first?.title, old.title)
        XCTAssertEqual(data.asLibrarySection(selected: .init(title: "English", language: "en")).versions.last?.title, "English")
        for other in [try package(count: 13), try package(license: "CC-BY-NC")] {
            let actual = other.asLibrarySection()
            XCTAssertFalse(DefaultEditionPolicy.isPreferred(actual))
            XCTAssertEqual(actual.versions.map(\.title), [old.title, english])
            XCTAssertTrue(actual.segments[1].primaryText.isEmpty)
        }
        XCTAssertEqual(try package("Other Work").asLibrarySection().versions.map(\.title), [old.title, "English"])
        let row = page.segments[2].locator
        let link = LibraryRelatedSource(locator: row, displayRef: "Berakhot 2a:3", heRef: nil,
            category: "Talmud", type: "link", collectiveTitle: nil, heCollectiveTitle: nil,
            primaryText: "ישן", translation: "Old", versionTitle: old.title, heVersionTitle: nil,
            license: "Copyright", anchorRefs: ["Comment 1:1"])
        let preview = DefaultEditionPolicy.preview(link)
        XCTAssertNil(preview.primaryText)
        XCTAssertNil(preview.translation)
        XCTAssertEqual(preview.anchorRefs, link.anchorRefs)
        XCTAssertEqual(DefaultEditionPolicy.snippet(for: preview.locator, in: page), source + " 3")
    }
}

// Apple integration
extension MishnahEditionTests {
    @MainActor
    func testSavedTabSearchBookmarkAndHistoryRetainThePassage() async throws {
        let data = try fixture()
        let locator = data.asLibrarySection(selected: old).segments[2].locator
        let current = data.asLibrarySection().segments[2].locator
        for choice in [nil, old] {
            var tab = ReaderState()
            tab.currentLocator = locator
            tab.selectedTextVersion = choice
            let restored = try JSONDecoder().decode(ReaderState.self, from: JSONEncoder().encode(tab))
            XCTAssertEqual(restored.currentLocator, current)
            XCTAssertEqual(restored.selectedTextVersion, choice)
        }
        let hit = SearchResultItem(archive: "Sefaria", tableName: key, bookId: 12, bookTitle: key,
            page: 1, part: 1, attributedText: NSAttributedString(string: "שלושה"),
            backendLocator: locator, versionTitle: old.title, resultLanguage: old.language)
        let token = try XCTUnwrap(SavedSearchPassage(hit, order: 0)?.token)
        let saved = try XCTUnwrap(SavedSearchPassage(token: token))
        XCTAssertEqual(saved.locator, current)
        XCTAssertEqual(saved.version, old.title)
        XCTAssertEqual(saved.snippet, "שלושה")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("locators.json")
        let store = QualifiedLocatorStore(fileURL: url)
        try await store.record(locator, title: key)
        try await store.setFavorite(true, locator: locator, title: key)
        try await store.associate(locator, withLegacyKey: "test-bookmark")
        let reopened = QualifiedLocatorStore(fileURL: url)
        let entries = await reopened.entries()
        let bookmark = await reopened.locator(forLegacyKey: "test-bookmark")
        XCTAssertEqual(bookmark, current)
        XCTAssertEqual(entries.map(\.locator), [current])
        XCTAssertEqual(entries.first?.isFavorite, true)
    }

    private struct OtzariaMetadata: LibraryWorkMetadataProviding {
        func workMetadata(for workKey: String) async throws -> LibraryWorkMetadata? {
            .init(workKey: workKey, title: "משנה ברכות",
                  factualFields: [.init(key: "source", label: "Source", value: "ToratEmet")])
        }
    }

    @MainActor
    func testMixedOtzariaUnitAndSavedRendering() async throws {
        let coordinator = BackendCoordinator(initialBackend: .otzaria)
        coordinator.register(.init(id: .otzaria, sourceDescription: "test", capabilities: [],
            workMetadata: OtzariaMetadata(), usesNativeMaayanotDataPath: true, invalidateTransientState: {}))
        let credits = try await coordinator.credits(for: "book:34")
        XCTAssertEqual(credits.map(\.publisher), ["Sefaria", "ToratEmet"])
        let ref = "משנה ברכות, א, ג"
        let line = try XCTUnwrap(MishnahEditionPolicy.otzariaLine(title: "משנה ברכות", heRef: ref, original: "שלושה"))
        let display = try OtzariaReadingUnitService.presentation(for: [
            .init(id: 700, lineIndex: 7, html: "<h2>פרק</h2>", heRef: ref),
            .init(id: 702, lineIndex: 9, html: "שלושה", heRef: ref),
            .init(id: 705, lineIndex: 12, html: "סוף", heRef: "משנה ברכות 12")
        ], bookID: 34, title: "משנה ברכות")
        XCTAssertEqual(display.anchors.map(\.id), [700, 702, 705])
        XCTAssertNil(display.anchors[0].originalText)
        XCTAssertEqual(display.anchors[1].originalText, "שלושה")
        XCTAssertNil(display.anchors[2].originalText)
        for anchor in display.anchors {
            XCTAssertEqual((display.plainText as NSString).substring(with: anchor.range), anchor.text)
        }
        let unit = OtzariaReadingUnit(id: "test", bookId: 34, tocEntryId: nil, title: nil, level: nil,
            startLineIndex: 7, endLineIndex: 12, sourceLineIndices: [7, 9, 12], lineAnchors: display.anchors,
            html: display.html, plainText: display.plainText, heRef: nil)
        let page = OtzariaInspectorDocumentMapper.section(from: unit, previousStartLineIndex: nil, nextStartLineIndex: nil)
        let original = OtzariaInspectorDocumentMapper.section(from: unit, previousStartLineIndex: nil,
            nextStartLineIndex: nil, originalRows: true)
        XCTAssertEqual(page.segments.map(\.locator), original.segments.map(\.locator))
        XCTAssertEqual(original.segments[1].primaryText, "שלושה")
        XCTAssertEqual(page.segments[1].primaryText, line.text)
        XCTAssertEqual(page.segments[1].locator.position, .legacyLine(9))
        let displayed = try await coordinator.credits(for: page)
        XCTAssertEqual(displayed, Array(credits.reversed()))
        let previousText = LibraryReaderRenderModel(section: original, preferredMode: .source).text
        let newText = LibraryReaderRenderModel(section: page, preferredMode: .source).text
        XCTAssertNotEqual(OtzariaReaderSourceAnchor.fingerprint(previousText), OtzariaReaderSourceAnchor.fingerprint(newText))
    }

    func testOldDiskEntryIsBypassedAndNoConnectionStillOpens() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let cache = SefariaDiskCache(directory: root)
        let data = try fixture()
        let dto = SefariaTextsV3DTO(versions: data.versions, ref: data.ref, heRef: nil, sectionRef: data.ref,
                                   next: nil, prev: nil, indexTitle: key)
        let legacyKey = Data(data.ref.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_")
        try await cache.encode(dto, as: "section-b-" + legacyKey)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [EditionResponse.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let remote = SefariaRemoteStore(client: SefariaHTTPClient(session: session), cache: cache)
        let locator = data.asLibrarySection().locator
        let first = try await remote.section(at: locator)
        XCTAssertEqual(first.origin, .remote)
        XCTAssertEqual(first.segments.first?.translation, "New")
        let second = try await remote.section(at: locator)
        XCTAssertEqual(second.origin, .diskCache)
        XCTAssertEqual(second.versions.first?.title, MishnahEditionPolicy.edition.title)
        let offline = SefariaOfflineStore(paths: .init(root: root))
        let hybrid = SefariaHybridStore(offline: offline, remote: remote, navigation: remote)
        let withTranslation = try await hybrid.section(at: locator)
        XCTAssertEqual(withTranslation.segments.first?.translation, "New")
        let missing = TextLocator(backend: .sefaria, workKey: key, position: .canonicalRef(key + " 2"))
        let direct = try await offline.section(at: missing)
        let local = try await hybrid.section(at: missing)
        XCTAssertEqual(direct, local)
        XCTAssertEqual(local.origin, .offline)
        XCTAssertEqual(local.versions.first?.credit.license, .publicDomain)
    }

    func testDownloadedSourceWithoutVilnaCanStillBeChosen() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = SefariaOfflinePaths(root: root)
        let book = paths.expandedBooks.appendingPathComponent(SefariaOfflinePaths.safeComponent(key))
        try FileManager.default.createDirectory(at: book, withIntermediateDirectories: true)
        func write(_ value: Any, _ file: String) throws {
            try JSONSerialization.data(withJSONObject: value).write(to: book.appendingPathComponent(file))
        }
        let versions = [["versionTitle": old.title, "language": "he", "license": "Copyright"],
                        ["versionTitle": "English", "language": "en", "license": "CC-BY"]]
        try write(["title": key, "versions": versions], key + "_index.json")
        try write(["ref": key + " 1", "indexTitle": key, "versions": versions], key + " 1.metadata.json")
        // The exporter names each file with the first eight hex digits of the title's MD5.
        try write(["ישן"], key + " 1.e20d1834.he.json")
        try write(["First"], key + " 1.78463a38.en.json")
        let store = SefariaOfflineStore(paths: paths)
        let locator = TextLocator(backend: .sefaria, workKey: key, position: .canonicalRef(key + " 1"))
        let normal = try await store.section(at: locator)
        let exact = try await store.section(at: locator, selected: old)
        XCTAssertEqual(normal.versions.first?.title, MishnahEditionPolicy.edition.title)
        XCTAssertEqual(normal.segments.first?.translation, "First")
        XCTAssertEqual(exact.segments.first?.primaryText, "ישן")
        XCTAssertEqual(exact.versions.first?.credit.license, .copyright)
    }

    func testHybridPrefersOnlineOverOldPackageAndFallsBackOffline() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = SefariaOfflinePaths(root: root)
        let book = paths.expandedBooks.appendingPathComponent(SefariaOfflinePaths.safeComponent("Berakhot"))
        try FileManager.default.createDirectory(at: book, withIntermediateDirectories: true)
        let versions = [["versionTitle": old.title, "language": "he", "license": "Copyright"]]
        func write(_ value: Any, _ file: String) throws {
            try JSONSerialization.data(withJSONObject: value).write(to: book.appendingPathComponent(file))
        }
        try write(["title": "Berakhot", "versions": versions], "Berakhot_index.json")
        for ref in ["Berakhot 2a", "Berakhot 10a"] {
            try write(["ref": ref, "indexTitle": "Berakhot", "versions": versions], ref + ".metadata.json")
            try write(["ישן"], ref + ".e20d1834.he.json")
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [EditionResponse.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let remote = SefariaRemoteStore(client: SefariaHTTPClient(session: session), cache: .init(directory: root))
        let hybrid = SefariaHybridStore(offline: .init(paths: paths), remote: remote, navigation: remote)
        let locator = TextLocator(backend: .sefaria, workKey: "Berakhot", position: .canonicalRef("Berakhot 2a"))
        let exact = try await hybrid.section(at: locator, version: old)
        XCTAssertEqual(exact.versions.first?.title, old.title)
        let online = try await hybrid.section(at: locator)
        XCTAssertEqual(online.origin, .remote)
        XCTAssertTrue(DefaultEditionPolicy.isPreferred(online))
        let offline = try await hybrid.section(at: .init(backend: .sefaria, workKey: "Berakhot",
                                                         position: .canonicalRef("Berakhot 10a")))
        XCTAssertEqual(offline.origin, .offline)
        XCTAssertEqual(offline.versions.first?.title, old.title)
        XCTAssertEqual(offline.credits(mode: .source).first?.license, .copyright)
    }

    func testRemoteExactPairFallbackExclusionsAndUnchangedDefault() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [EditionResponse.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let cache = SefariaDiskCache(directory: root)
        let remote = SefariaRemoteStore(client: SefariaHTTPClient(session: session), cache: cache)
        func read(_ work: String, _ address: String) async throws -> LibraryTextSection {
            try await remote.section(at: .init(backend: .sefaria, workKey: work, position: .canonicalRef(work + " " + address)))
        }
        let pair = try await read("Berakhot", "2a:4")
        XCTAssertEqual(pair.versions.map(\.license), ["CC-BY-SA", "Public Domain"])
        XCTAssertEqual(pair.segments[3].locator.position, .canonicalRef("Berakhot 2a:4"))
        let cached = try await read("Berakhot", "2a")
        XCTAssertEqual(cached.origin, .diskCache)
        for address in ["2b", "3a", "3b"] {
            let fallback = try await read("Berakhot", address)
            XCTAssertEqual(fallback.versions.first?.title, old.title)
            XCTAssertEqual(fallback.credits(mode: .source).first?.license, .copyright)
            XCTAssertEqual(fallback.segments.first?.primaryText, "ישן")
            let again = try await read("Berakhot", address)
            XCTAssertEqual(again.origin, .remote)
        }
        let excluded = try await read("Berakhot", "11a")
        XCTAssertEqual(excluded.versions.first?.title, old.title)
        let original = try await read("Other Work", "1")
        XCTAssertEqual(original.versions.first?.title, old.title)
        let legacyKey = Data("Other Work 1".utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_")
        let legacy: SefariaTextsV3DTO? = await cache.decode("section-b-" + legacyKey)
        XCTAssertEqual(legacy?.versions.first?.versionTitle, old.title)
    }

}

private final class EditionResponse: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        if let url = request.url, !url.lastPathComponent.contains("Mishnah") {
            respondToGeneralRequest(url)
            return
        }
        guard let url = request.url, url.path.hasSuffix("1"),
              let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              query.contains(.init(name: "version", value: "hebrew|" + MishnahEditionPolicy.edition.title)),
              query.contains(.init(name: "version", value: "english|Mishnah Yomit by Dr. Joshua Kulp")),
              query.contains(.init(name: "fill_in_missing_segments", value: "0")),
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let data = #"{"indexTitle":"Mishnah Berakhot","ref":"Mishnah Berakhot 1","sectionRef":"Mishnah Berakhot 1","versions":[{"versionTitle":"Mishnah Yomit by Dr. Joshua Kulp","language":"en","isSource":false,"license":"CC-BY","text":["New","Two","Three","Four","Five"]}]}"#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(data.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    private func respondToGeneralRequest(_ url: URL) {
        let ref = url.lastPathComponent
        let unchanged = ref == "Other Work 1"
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let versions = items.filter { $0.name == "version" }.compactMap(\.value)
        let source = "Wikisource Talmud Bavli"
        let english = "Tractate Berakot by A. Cohen, Cambridge University Press, 1921"
        var rows: [[String: Any]] = []
        let fallback: [String: Any] = ["language": "he", "isSource": true, "versionTitle": "Earlier source",
                                       "license": "Copyright", "text": ["ישן"]]
        if ref == "Berakhot 10a" {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        if ref == "Berakhot 2a", versions == ["hebrew|" + source, "english|" + english] {
            rows = [["language": "he", "isSource": true, "versionTitle": source,
                     "license": "CC-BY-SA", "text": Array(repeating: "מקור", count: 14)],
                    ["language": "en", "isSource": false, "versionTitle": english,
                     "license": "Public Domain", "text": Array(repeating: "Translation", count: 14)]]
        } else if versions == ["source", "translation"], ref != "Berakhot 2a" {
            rows = [fallback]
        } else if versions == ["hebrew|" + source, "translation"], ref == "Berakhot 2b" {
            rows = [["language": "he", "isSource": true, "versionTitle": source,
                     "license": "CC-BY-SA", "text": ["", " "]]]
        } else if versions == ["hebrew|" + source, "translation"], ref == "Berakhot 3a" {
            rows = [fallback]
        } else if versions == ["hebrew|" + source, "translation"], ref == "Berakhot 3b" {
            rows = []
        } else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        guard items.contains(.init(name: "fill_in_missing_segments", value: unchanged ? "1" : "0")),
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil),
              let data = try? JSONSerialization.data(withJSONObject: [
                "ref": ref, "sectionRef": ref, "indexTitle": unchanged ? "Other Work" : "Berakhot", "versions": rows
              ]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
