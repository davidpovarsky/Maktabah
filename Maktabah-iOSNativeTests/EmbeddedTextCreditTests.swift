import Foundation
import XCTest
@testable import Maayanot

final class EmbeddedTextCreditTests: XCTestCase {
    private typealias Adapter = SefariaEmbeddedTextAdapter
    private let work = "Mishnah Peah"
    private var locator: TextLocator {
        TextLocator(backend: .sefariaEmbedded, workKey: work, position: .canonicalRef("\(work) 1"))
    }

    @MainActor
    func testFirstChapterNeedsNoEngineOrDownloadedIndex() async throws {
        let root = TextLocator(backend: .sefariaEmbedded, workKey: work, position: .canonicalRef(work))
        let book = LibraryWork(locator: root, title: work, heTitle: nil, categories: [], description: nil)
        let first = try await SefariaEmbeddedNavigationAdapter.shared.firstReadingUnit(for: book)
        XCTAssertEqual(first, locator)
    }

    @MainActor
    func testUntitledSearchAndTypedReferenceKeepTheCanonicalTractate() async throws {
        let ref = "\(work) 1:3"
        let target = try await SefariaEmbeddedNavigationAdapter.shared.normalizedLocator(for: ref)
        XCTAssertEqual(target.workKey, work)
        XCTAssertEqual(target.position, .canonicalRef(ref))
        XCTAssertEqual(SefariaEmbeddedSearchAdapter.workKey(ref: ref, title: ref), work)
        XCTAssertEqual(SefariaEmbeddedSearchAdapter.workKey(ref: ref, title: nil), work)
        XCTAssertEqual(SefariaEmbeddedSearchAdapter.workKey(ref: "I Samuel 1:3", title: nil), "I Samuel")
        let commentary = "Commentary on \(work)"
        XCTAssertEqual(SefariaEmbeddedSearchAdapter.workKey(ref: "\(commentary) 1:3", title: commentary), commentary)
    }

    func testExplicitRequestCannotFallBackToADifferentEdition() throws {
        let choice = LibraryTextVersionSelection(title: "A", language: "he")
        let json = try Adapter.textParameters(ref: "Test 1", versions: [choice])
        let params = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        XCTAssertEqual(params["versions"] as? [String: String], ["he": "A"])
        XCTAssertEqual(params["fallbackOnDefaultVersions"] as? Bool, false)
        XCTAssertEqual(params["failSilently"] as? Bool, true)
        let section = try Adapter.decodeSection([
            "heVersionTitle": "B", "he": ["מקור"]
        ], at: locator, versions: [choice])
        XCTAssertThrowsError(try Adapter.displayedSection(section, version: choice))
    }

    func testOnlyTheSourceChangesAndAnExplicitChoiceSurvives() throws {
        let section = try Adapter.decodeSection(["origin": "remote", "textContent": [
            "sectionRef": "\(work) 1", "heVersionTitle": "A", "heLicense": "Copyright",
            "heVersionSource": "https://example.org/book", "heVersionNotes": "Note",
            "versionTitle": "B", "license": "CC-BY", "content": [
                ["segmentNumber": "1", "he": "מקור", "text": "Example"]
            ]
        ]], at: locator)
        XCTAssertEqual(section.versions.map(\.title), ["A", "B"])
        XCTAssertEqual(section.versions.map(\.isSource), [true, false])
        XCTAssertEqual(section.versions.map(\.license), ["Copyright", "CC-BY"])
        XCTAssertEqual(section.versions.first?.sourceURL?.host, "example.org")
        XCTAssertEqual(section.versions.first?.notes, "Note")
        XCTAssertEqual(try Adapter.displayedSection(section, version: .init(title: "A", language: "he")), section)
        for choice: LibraryTextVersionSelection? in [nil, .init(title: "B", language: "en")] {
            let page = try Adapter.displayedSection(section, version: choice)
            XCTAssertEqual(page.versions.first?.title, MishnahEditionPolicy.preferred(for: work)?.title)
            XCTAssertEqual(page.versions.first?.license, "Public Domain")
            XCTAssertEqual(page.versions.last, section.versions.last)
            XCTAssertEqual(page.segments.first?.locator, section.segments.first?.locator)
            XCTAssertEqual(page.segments.first?.translation, "Example")
            XCTAssertNotEqual(page.segments.first?.primaryText, "מקור")
        }
    }

    func testOfflinePointersIdentifyJustTheSelectedVersions() throws {
        let json: [String: Any] = ["origin": "offline", "textContent": [
            "he": ["מקור"], "text": ["Example"], "versions": [
                ["language": "he", "versionTitle": "A"], ["language": "en", "versionTitle": "B"],
                ["language": "he", "versionTitle": "C"]
            ]
        ]]
        let index = [TextVersionMetadata(title: "C", language: "he", actualLanguage: "he",
            sourceURL: nil, license: "CC0", notes: nil, isPrimary: false, heTitle: "דוגמה")]
        let section = try Adapter.decodeSection(json, at: locator, index: index)
        XCTAssertEqual(section.origin, .offline)
        XCTAssertEqual(section.versions.map(\.title), ["A", "B"])
        XCTAssertNil(section.versions.first?.license)
        let choice = LibraryTextVersionSelection(title: "C", language: "he")
        let chosen = try Adapter.decodeSection(json, at: locator, versions: [choice], index: index)
        XCTAssertEqual(chosen.versions.map(\.title), ["C", "B"])
        XCTAssertEqual(chosen.versions.first?.license, "CC0")
        XCTAssertEqual(chosen.versions.first?.heTitle, "דוגמה")
        XCTAssertEqual(chosen.versions.first?.isSource, true)
    }

    func testChapterOutsideTheEditionKeepsItsDownloadedCredit() throws {
        let key = "Mishnah Bikkurim"
        let chapter = TextLocator(backend: .sefariaEmbedded, workKey: key, position: .canonicalRef("\(key) 4"))
        let index = [TextVersionMetadata(title: "Other", language: "he", actualLanguage: "he",
            sourceURL: nil, license: "CC-BY", notes: nil, isPrimary: true)]
        let section = try Adapter.decodeSection(["origin": "offline", "textContent": [
            "he": ["מקור"], "versions": [["language": "he", "versionTitle": "Other"]]
        ]], at: chapter, index: index)
        let page = try Adapter.displayedSection(section, version: nil)
        XCTAssertEqual(page.segments.first?.primaryText, "מקור")
        XCTAssertEqual(page.versions.first?.title, "Other")
        XCTAssertEqual(page.versions.first?.license, "CC-BY")
        XCTAssertThrowsError(try Adapter.displayedSection(section, version: MishnahEditionPolicy.preferred(for: key)))
    }

    func testMixedAndEmptyLanguagesCannotIdentifyALine() throws {
        let section = try Adapter.decodeSection([
            "heVersionTitle": "Merged from A, C", "he": ["מקור"],
            "versionTitle": "B", "text": [""]
        ], at: locator)
        XCTAssertTrue(section.versions.isEmpty)
    }

    func testRelatedSourceReplacesThePreviewAtItsOwnRef() throws {
        let data = Data(#"[{"ref":"Mishnah Peah 1:1","indexTitle":"Mishnah Peah","he":"מקור","text":"Example","heVersionTitle":"A"}]"#.utf8)
        let body = try JSONDecoder().decode(SefariaEmbeddedRelationshipsAdapter.RelatedBody.self, from: data)
        let links = try SefariaEmbeddedRelationshipsAdapter.decodeLinks(body, reference: "Genesis 1", catalogWorkKeys: [work])
        let link = try XCTUnwrap(links.first)
        XCTAssertEqual(link.locator.position, .canonicalRef("\(work) 1:1"))
        XCTAssertEqual(link.versionTitle, MishnahEditionPolicy.preferred(for: work)?.title)
        XCTAssertEqual(link.heVersionTitle, MishnahEditionPolicy.metadata(for: work)?.heTitle)
        XCTAssertNotEqual(link.primaryText, "מקור")
        XCTAssertEqual(link.translation, "Example")
    }

    func testRelatedSourceWithAnEnglishOverrideDefersTheOldTranslation() throws {
        let key = "Mishnah Berakhot"
        let data = Data(#"[{"ref":"Mishnah Berakhot 1:1","indexTitle":"Mishnah Berakhot","he":"מקור","text":"Old"}]"#.utf8)
        let body = try JSONDecoder().decode(SefariaEmbeddedRelationshipsAdapter.RelatedBody.self, from: data)
        let links = try SefariaEmbeddedRelationshipsAdapter.decodeLinks(body, reference: "Genesis 1", catalogWorkKeys: [key])
        let link = try XCTUnwrap(links.first)
        XCTAssertEqual(link.versionTitle, MishnahEditionPolicy.edition.title)
        XCTAssertNil(link.translation)
        XCTAssertEqual(Adapter.defaults(at: link.locator).map(\.selection.language), ["en"])
    }

    func testEmptyOfflineResponseAndSparseTranslationKeepAddresses() throws {
        let empty = try Adapter.decodeSection(["isOffline": true], at: locator)
        XCTAssertEqual(empty.versions.first?.title, MishnahEditionPolicy.edition.title)
        let sparse = try Adapter.decodeSection(["textContent": [
            "sectionRef": work + " 1", "text": ["One", NSNull(), "Three"] as [Any]
        ]], at: locator)
        let result = try Adapter.displayedSection(sparse, version: nil)
        XCTAssertNil(result.segments[1].translation)
        XCTAssertEqual(result.segments[2].translation, "Three")
        let numbered = try Adapter.decodeSection(["textContent": [
            "sectionRef": work + " 1", "content": [["segmentNumber": 3, "text": "Third"]]
        ]], at: locator)
        XCTAssertEqual(try Adapter.displayedSection(numbered, version: nil).segments[2].translation, "Third")
    }

    private func talmud(_ address: String) -> TextLocator {
        TextLocator(backend: .sefariaEmbedded, workKey: "Berakhot", position: .canonicalRef("Berakhot " + address))
    }

    func testTwoRolesInOneStrictReadKeepThePackagePointersAndHoles() async throws {
        let location = talmud("2a")
        let choices = Adapter.defaults(at: location).map(\.selection)
        XCTAssertEqual(choices.map(\.language), ["he", "en"])
        let entries = Adapter.defaults(at: location)
        let count = try XCTUnwrap(entries.first?.expectedCount)
        let index = entries.map {
            TextVersionMetadata(title: $0.selection.title, language: $0.selection.language, actualLanguage: nil,
                                sourceURL: nil, license: $0.license, notes: nil, isPrimary: $0.role == .source)
        }
        let titles = Dictionary(uniqueKeysWithValues: choices.map { ($0.language, $0.title) })
        let json = try Adapter.textParameters(ref: location.position.description, versions: choices)
        let params = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        XCTAssertEqual(params["versions"] as? [String: String], titles)
        XCTAssertEqual(params["fallbackOnDefaultVersions"] as? Bool, false)
        var calls = 0
        let page = try await Adapter.defaultSection(at: location) { versions in
            calls += 1
            XCTAssertEqual(versions, choices)
            let pointers = [["language": "he", "versionTitle": "Old"], ["language": "en", "versionTitle": "Other"]]
                + choices.map { ["language": $0.language, "versionTitle": $0.title] }
            return try Adapter.decodeSection(["origin": "offline", "textContent": [
                "he": Array(repeating: "מקור", count: count) + [""],
                "text": [""] + Array(repeating: "More", count: count), "versions": pointers
            ]], at: location, versions: versions, index: index)
        }
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(page.versions.map(\.title), choices.map(\.title))
        XCTAssertEqual(page.segments.last?.primaryText, "")
        XCTAssertEqual(page.segments.last?.translation, "More")
    }

    func testMissingOrEmptyTranslationRetriesWithoutItAndKeepsActualCredit() async throws {
        let location = talmud("2a")
        let choices = Adapter.defaults(at: location).map(\.selection)
        let source = try XCTUnwrap(choices.first)
        let translation = try XCTUnwrap(choices.last)
        let entry = try XCTUnwrap(Adapter.defaults(at: location).first)
        for missing in [true, false] {
            var calls: [[LibraryTextVersionSelection]] = []
            let page = try await Adapter.defaultSection(at: location) { versions in
                calls.append(versions)
                let first = calls.count == 1
                return try Adapter.decodeSection([
                    "heVersionTitle": source.title, "heLicense": entry.license,
                    "he": Array(repeating: "מקור", count: entry.expectedCount),
                    "versionTitle": first && !missing ? translation.title : "Original",
                    "text": [first && !missing ? "<br>" : "Example"], "license": "Copyright"
                ], at: location, versions: versions)
            }
            XCTAssertEqual(calls, [choices, [source]])
            XCTAssertEqual(page.versions.map(\.title), [source.title, "Original"])
            XCTAssertEqual(page.versions.last?.license, "Copyright")
        }
    }

    func testExclusionsAndUntabledWorksMakeOnlyTheOriginalRequest() async throws {
        XCTAssertEqual(Adapter.defaults(at: talmud("2b:1")).map(\.selection.language), ["he"])
        let untouched = TextLocator(backend: .sefariaEmbedded, workKey: "Example", position: .canonicalRef("Example 1"))
        for location in [talmud("11a:3"), untouched] {
            let original = try Adapter.decodeSection(["heVersionTitle": "Original", "he": ["מקור"]], at: location)
            var calls = 0
            let page = try await Adapter.defaultSection(at: location) { versions in
                calls += 1
                XCTAssertTrue(versions.isEmpty)
                let json = try Adapter.textParameters(ref: location.position.description, versions: versions)
                let params = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
                XCTAssertNil(params["versions"])
                XCTAssertEqual(params["fallbackOnDefaultVersions"] as? Bool, true)
                return original
            }
            XCTAssertEqual(calls, 1)
            XCTAssertEqual(page, original)
        }
    }

    func testReturnedSectionIsCheckedForExclusionsBeforeDisplay() async throws {
        let location = talmud("2a")
        let excluded = talmud("11a")
        let choices = Adapter.defaults(at: location).map(\.selection)
        var calls: [[LibraryTextVersionSelection]] = []
        let page = try await Adapter.defaultSection(at: location) { versions in
            calls.append(versions)
            return try Adapter.decodeSection([
                "heVersionTitle": versions.first?.title ?? "Original", "he": ["מקור"],
                "versionTitle": versions.last?.title ?? "Other", "text": ["Text"]
            ], at: excluded, versions: versions)
        }
        XCTAssertEqual(calls, [choices, []])
        XCTAssertEqual(page.versions.map(\.title), ["Original", "Other"])
    }

    func testOfflineMissUsesDownloadedTextWithoutInventingItsEdition() async throws {
        let location = TextLocator(backend: .sefariaEmbedded, workKey: "Amos", position: .canonicalRef("Amos 1"))
        var calls = 0
        let page = try await Adapter.defaultSection(at: location) { versions in
            calls += 1
            if !versions.isEmpty { throw SefariaRPCError(code: "EXECUTION_ERROR", message: "Return to Nav") }
            return try Adapter.decodeSection(["origin": "offline", "textContent": [
                "text": ["Example"], "versionTitle": "Installed", "license": "CC-BY-NC"
            ]], at: location)
        }
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(page.origin, .offline)
        XCTAssertEqual(page.versions.first?.title, "Installed")
        XCTAssertEqual(page.versions.first?.license, "CC-BY-NC")
    }

    func testFailedPairStillFindsAnInstalledPreferredTranslation() async throws {
        let location = talmud("2a")
        let rules = Adapter.defaults(at: location)
        let translation = try XCTUnwrap(rules.first { $0.role == .translation })
        var calls: [[String]] = []
        let page = try await Adapter.defaultSection(at: location) { versions in
            calls.append(versions.map(\.language))
            guard versions == [translation.selection] else {
                throw SefariaRPCError(code: "EXECUTION_ERROR", message: "Return to Nav")
            }
            return try Adapter.decodeSection(["origin": "offline", "textContent": [
                "heVersionTitle": "Original", "he": ["מקור"], "versionTitle": translation.selection.title,
                "license": translation.license, "text": Array(repeating: "Example", count: translation.expectedCount)
            ]], at: location, versions: versions)
        }
        XCTAssertEqual(calls, [["he", "en"], ["he"], ["en"]])
        XCTAssertEqual(page.versions.map(\.title), ["Original", translation.selection.title])
    }

    func testPartialDownloadTriesOnlineAndRetainsEmbeddedAddresses() async throws {
        let location = TextLocator(backend: .sefariaEmbedded, workKey: "Amos", position: .canonicalRef("Amos 1"))
        let rule = try XCTUnwrap(Adapter.defaults(at: location).first)
        let response = try Adapter.decodeSection([
            "origin": "offline", "versionTitle": rule.selection.title, "license": rule.license, "text": ["Short"]
        ], at: location)
        let remote = TextLocator(backend: .sefaria, workKey: location.workKey, position: location.position)
        let next = TextLocator(backend: .sefaria, workKey: location.workKey, position: .canonicalRef("Amos 2"))
        let line = TextLocator(backend: .sefaria, workKey: location.workKey, position: .canonicalRef("Amos 1:1"))
        let online = LibraryTextSection(locator: remote, displayRef: "Amos 1", heRef: nil,
            segments: [.init(locator: line, heRef: nil, primaryText: "א", translation: "Online")],
            previous: nil, next: next, versions: response.versions, links: [], origin: .remote)
        let page = try await Adapter.defaultSection(at: location, online: { target in
            XCTAssertEqual(target, location)
            return Adapter.embeddedSection(online)
        }) { _ in response }
        XCTAssertEqual(page.locator, location)
        XCTAssertEqual(page.segments.first?.locator.backend, .sefariaEmbedded)
        XCTAssertEqual(page.segments.first?.translation, "Online")
        XCTAssertEqual(page.next?.backend, .sefariaEmbedded)
        XCTAssertEqual(page.next?.position, next.position)
    }

    func testLicenceDriftAndACompletelyAbsentEditionUseProviderMetadata() async throws {
        let location = TextLocator(backend: .sefariaEmbedded, workKey: "Amos", position: .canonicalRef("Amos 1"))
        let rule = try XCTUnwrap(Adapter.defaults(at: location).first)
        for absent in [true, false] {
            var calls = 0
            let page = try await Adapter.defaultSection(at: location) { versions in
                calls += 1
                if versions.isEmpty {
                    return try Adapter.decodeSection(["versionTitle": "Original", "license": "CC-BY-NC",
                                                      "text": ["Fallback"]], at: location)
                }
                if absent { return try Adapter.decodeSection(["text": []], at: location, versions: versions) }
                return try Adapter.decodeSection(["versionTitle": rule.selection.title, "license": "Copyright",
                    "text": Array(repeating: "Example", count: rule.expectedCount)], at: location, versions: versions)
            }
            XCTAssertEqual(calls, 2)
            XCTAssertEqual(page.versions.first?.license, "CC-BY-NC")
            XCTAssertEqual(page.segments.first?.translation, "Fallback")
        }
    }

    func testAProviderDefaultOfOnlyPaddingCannotBecomeAnEmptyPage() throws {
        let section = try Adapter.decodeSection(["he": [" "], "text": ["<br>"]], at: talmud("11a"))
        XCTAssertThrowsError(try Adapter.displayedSection(section, version: nil))
    }

    func testRetiredVisitAndCorruptPackageDoNotStartAnotherRead() async throws {
        for code in ["CANCELLED", "STALE_GENERATION", "EXECUTION_ERROR"] {
            var calls = 0
            do {
                _ = try await Adapter.defaultSection(at: talmud("2a")) { _ in
                    calls += 1
                    throw SefariaRPCError(code: code, message: "Corrupt file")
                }
                XCTFail("Unexpected success")
            } catch let error as SefariaRPCError {
                XCTAssertEqual(error.code, code)
            }
            XCTAssertEqual(calls, 1)
        }
    }
}
