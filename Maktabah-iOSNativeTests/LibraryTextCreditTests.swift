import Foundation
import Testing
@testable import Maayanot

@Suite("Credits follow edition metadata and documented project terms")
struct LibraryTextCreditTests {
    @Test func labelsKeepPublisherWordingAndRestrictions() {
        let cases: [(String?, LibraryTextCredit.License, String?)] = [
            (nil, .unknown, nil), ("", .unknown, nil), (" Unknown ", .unknown, nil),
            ("PD", .publicDomain, nil), ("Public Domain", .publicDomain, nil),
            ("Copyright", .copyright, nil), ("CC0", .cc0, nil), ("CC0 1.0 Universal", .cc0, "1.0"),
            ("CC-BY", .ccBY, nil), ("cc by-sa", .ccBYSA, nil), ("CC-BY-ND", .ccBYND, nil),
            ("CC-BY-NC", .ccBYNC, nil), ("CC-BY-NC-SA-2.5", .ccBYNCSA, "2.5"),
            (" CC BY-NC-ND 4.0 International ", .ccBYNCND, "4.0"),
            ("CC BY-SA subject to permission", .unknown, nil), ("Not Public Domain", .unknown, nil),
            ("CC BY-NC 3.0 IL", .unknown, nil)
        ]
        for (label, license, version) in cases {
            let credit = LibraryTextCredit(role: .source, rawLicense: label)
            #expect(credit.rawLicense == label)
            #expect(credit.license == license)
            #expect(credit.licenseVersion == version)
            if version == nil { #expect(credit.licenseURL == nil) }
        }
        #expect(LibraryTextCredit(role: .source, rawLicense: "CC0 1.0").licenseURL?.absoluteString ==
                "https://creativecommons.org/publicdomain/zero/1.0/")
        #expect(LibraryTextCredit(role: .source, rawLicense: "CC BY-NC-ND 4.0").licenseURL?.absoluteString ==
                "https://creativecommons.org/licenses/by-nc-nd/4.0/")
    }

    @Test func offlineCreditRoundTrips() throws {
        let credit = LibraryTextCredit(
            title: "Example", heTitle: "דוגמה", language: "fr", role: .translation,
            publisher: "Example Press", sourceURL: URL(string: "https://example.org/edition"),
            rawLicense: "CC-BY 3.0", notes: "Revised", licenseEvidenceURL: URL(string: "https://example.org/terms")
        )
        let decoded = try JSONDecoder().decode(LibraryTextCredit.self, from: JSONEncoder().encode(credit))
        #expect(decoded == credit)
        #expect(decoded.license == .ccBY)
        #expect(decoded.licenseURL?.absoluteString == "https://creativecommons.org/licenses/by/3.0/")
    }

    @Test func otzariaUsesExactSourceNamesAndCitesItsLabel() {
        let labels: [(String, LibraryTextCredit.License, String?)] = [
            ("wikiSource", .ccBYSA, "4.0"), ("ויקיטקסט", .ccBYSA, "4.0"),
            (" Dicta ", .ccBYSA, "4.0"), ("דיקטה", .ccBYSA, "4.0"),
            ("ToratEmet", .ccBYNCSA, "2.5"), ("National-Library", .ccBYNCSA, "4.0"),
            ("Tashma", .copyright, nil), ("tashmaToOtzaria", .copyright, nil),
            ("BeitAharonVeYisraelToOtzaria", .copyright, nil), ("Beit-Aharon-VeYisrael", .copyright, nil),
            ("ToratEmetToOtzaria", .ccBYNCSA, "2.5"), ("National-LibraryToOtzaria", .ccBYNCSA, "4.0"),
            ("DictaToOtzaria", .ccBYSA, "4.0"), ("wikisourceToOtzaria", .ccBYSA, "4.0")
        ]
        for (name, license, version) in labels {
            let credit = LibraryTextCredit.otzaria(sourceName: name)
            #expect(credit.publisher == name.trimmingCharacters(in: .whitespaces))
            #expect(credit.role == .source)
            #expect(credit.license == license)
            #expect(credit.licenseVersion == version)
            #expect(credit.licenseEvidenceURL?.scheme == "https")
            #expect(credit.sourceURL?.scheme == "https")
        }
        #expect(LibraryTextCredit.otzaria(sourceName: "Pninim").rawLicense == "GNU FDL v1.3")
    }

    @Test func aProjectAloneCannotIdentifyAnEdition() {
        for name in ["Sefaria", "sefariaToOtzaria", "wikiJewishBooksToOtzaria", "ספריא", "Ben-Yehuda", "MoreBooks", "Otzaria", "Dicta and others", "Unlisted"] {
            let credit = LibraryTextCredit.otzaria(sourceName: name)
            #expect(credit.publisher != nil)
            #expect(credit.title == nil)
            #expect(credit.heTitle == nil)
            #expect(credit.license == .unknown)
            #expect(credit.licenseURL == nil)
        }
        #expect(LibraryTextCredit.otzaria(sourceName: "Unknown").publisher == nil)
        #expect(LibraryTextCredit.otzaria(sourceName: nil).license == .unknown)
    }
}
