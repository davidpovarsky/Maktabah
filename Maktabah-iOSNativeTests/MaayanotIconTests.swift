import SwiftUI
import XCTest
@testable import Maayanot

/// Every line of `MaayanotIcon` shows a real icon.
final class MaayanotIconTests: XCTestCase {
    func testEveryIconIsARealSymbol() {
        for icon in MaayanotIcon.allCases {
            // A wrong name would leave an empty space on the screen, without an error.
            XCTAssertNotNil(UIImage(icon: icon), "\(icon) has no picture")
            XCTAssertNotNil(UIImage(systemName: icon.systemName), "\(icon): \(icon.systemName) is not an Apple symbol")
            XCTAssertEqual(UIImage(icon: icon)?.isSymbolImage, true, "\(icon) does not follow text size and colour")
        }
    }

    /// These shared a symbol, sometimes in one menu, so the icon did not tell them apart.
    func testMeaningsThatStandSideBySideHaveTheirOwnSymbol() {
        for icons: [MaayanotIcon] in [[.copy, .copyWithSource, .passage, .commentators], [.continueReading, .studyLayout],
                                      [.studyPanel, .studyPanelOpen, .layoutParallel],
                                      // Options of one menu or one form.
                                      [.wordDistance, .sameParagraph, .sameSection],
                                      [.allWords, .anyWord, .mostWords, .wordCount],
                                      [.relevance, .catalogueOrder, .timeline, .reverseOrder],
                                      [.exactPhrase, .searchOptions, .fuzzySearch, .zayitSearch],
                                      [.prefixes, .suffixes, .spellingVariants, .aramaic, .quotationMarks, .vowels, .cantillation],
                                      [.noChoice, .sameSection, .identicalText],
                                      [.plainNote, .formattedNote, .blockEditor, .appDefault],
                                      [.addNote, .noteElsewhere, .copyWithSource, .search, .studyChat],
                                      [.previousTab, .nextTab, .closeTab, .previousSection, .nextSection]] {
            XCTAssertEqual(Set(icons.map(\.systemName)).count, icons.count, "\(icons)")
        }
    }

    func testEveryIconHasAHebrewMeaningOfItsOwn() {
        let meanings = MaayanotIcon.allCases.map(\.meaning)
        XCTAssertFalse(meanings.contains(where: \.isEmpty))
        XCTAssertEqual(Set(meanings).count, meanings.count)
    }
}
