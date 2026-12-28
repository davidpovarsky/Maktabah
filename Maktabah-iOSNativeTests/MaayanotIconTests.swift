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
            if icon.artwork == .navonAppIcon { continue } // A picture, checked below.
            XCTAssertEqual(UIImage(icon: icon)?.isSymbolImage, true, "\(icon) does not follow text size and colour")
        }
    }

    /// Fails when HanlinSDK moves Navon's icon, or gives it a background that hides its shape.
    func testAskNavonShowsTheShapeOfNavonsAppIcon() throws {
        XCTAssertEqual(MaayanotIcon.assistant.artwork, .navonAppIcon)
        let shape = try XCTUnwrap(NavonAppIcon.shape, "Navon's icon was not found in HanlinSDK, or has no shape of its own")
        XCTAssertIdentical(UIImage(icon: .assistant), shape)
        XCTAssertEqual(shape.renderingMode, .alwaysTemplate, "The icon would not follow the text's colour")
        XCTAssertEqual(max(shape.size.width, shape.size.height), 24, accuracy: 1)
    }

    /// An icon that fills its square has no shape to show; Apple's symbol is better than a plain square.
    func testAnIconWithoutAShapeIsRefused() throws {
        let square = UIGraphicsImageRenderer(size: .init(width: 64, height: 64)).image { $0.fill(.init(x: 0, y: 0, width: 64, height: 64)) }
        XCTAssertNil(NavonAppIcon.shape(of: try XCTUnwrap(square.cgImage)))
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
                                      [.addNote, .noteElsewhere, .askElsewhere, .taskElsewhere, .shortcutActions, .copyWithSource, .search, .studyChat, .addOns],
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
