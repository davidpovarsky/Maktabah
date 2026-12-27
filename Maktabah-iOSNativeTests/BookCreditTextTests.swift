import XCTest
@testable import Maayanot

/// What the book's details say about a licence: true to the label, and never a guess.
final class BookCreditTextTests: XCTestCase {
    private func text(_ label: String?) -> String {
        LibraryTextCredit(title: "Edition", role: .source, rawLicense: label).licenseText
    }

    func testAMissingLicenceIsStatedAsUnknown() {
        let unknown = String(localized: "Licence not known")
        for label in [nil, "", " ", "unknown", "Unknown"] { XCTAssertEqual(text(label), unknown) }
    }

    func testAnUnrecognisedLabelIsShownAsWritten() {
        XCTAssertTrue(text("GNU FDL v1.3").contains("GNU FDL v1.3"))
        XCTAssertNotEqual(text("CC-BY-NC with exceptions"), text("CC-BY"))
    }

    func testNonCommercialIsNeverShownAsFree() {
        for label in ["CC-BY-NC", "CC-BY-NC-SA 4.0", "CC BY-NC-ND"] {
            XCTAssertEqual(text(label).contains(String(localized: "Public domain")), false)
            XCTAssertTrue(text(label).contains("NC"))
            XCTAssertNotEqual(text(label), text("CC-BY"))
        }
    }

    func testAnEditionWithoutANameIsNotGivenOne() {
        XCTAssertEqual(LibraryTextCredit(role: .source, publisher: "Sefaria").editionName,
                       String(localized: "Edition not known"))
    }
}
